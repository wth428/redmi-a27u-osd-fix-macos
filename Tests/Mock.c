// No hardware symbols or real EDID files are used by the test programs.
#include "Mock.h"
#include "../Sources/Bus.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static const char advertised[] =
    "(vcp(02 04 05 08 10 12 14(04 05 08 0B) 16 18 1A 60( 11 12 0F 10) "
    "62 CC(02 0D) B0 D6(01 05) DF )prot(monitor)type(LCD)cmds(01 02 03 07 0C F3)"
    "mccs_ver(2.2a)asset_eep(64)mpu_ver(FW:        V1.0.14)model(Model:     Mi Monitor)mswhql(1))";
static int value[256], queries, resets, unread, staleGets, staleCaps;
static uint8_t request[5];
static Fault fault;
static uint32_t delay;
static uint8_t checksum(const uint8_t *data, size_t n, uint8_t seed) {
    while (n--)
        seed ^= *data++;
    return seed;
}
void mock_setup(void) {
    memset(value, 0, sizeof value);
    value[0x60] = 16;
    value[0x10] = 35;
    value[0x62] = 20;
    value[0xca] = 2;
    value[0x12] = 75;
    value[0x14] = 5;
    value[0x16] = value[0x18] = value[0x1a] = 50;
    value[0xcc] = 13;
    value[0xc8] = 0x5605;
    value[0xdf] = 0x201;
    resets = queries = unread = staleGets = staleCaps = 0;
    delay = 0;
    fault = SIM_OK;
}
void mock_level(int32_t n) { value[0x10] = n; }
void mock_sim(Fault n) { fault = n; }
int32_t mock_resets(void) { return resets; }
int32_t mock_queries(void) { return queries; }
int bus_open(Bus *bus) {
    if (fault == SIM_ABSENT || (fault == SIM_DISCONNECT && resets))
        return RK_ABSENT;
    if (fault == SIM_MULTIPLE)
        return RK_MULTIPLE;
    bus->id = fault == SIM_NEW_SERVICE ? 2 : 1;
    bus->service = value;
    return 0;
}
void bus_close(Bus *bus) { bus->service = NULL; }
int bus_current(const Bus *bus) {
    if (fault == SIM_SERVICE_LOST || fault == SIM_MULTIPLE || fault == SIM_ABSENT)
        return 0;
    if (fault == SIM_SWAP_IN_GAP && unread == 1 && delay == 50000)
        return 0;
    return bus->id == (fault == SIM_NEW_SERVICE ? 2 : 1);
}
void bus_wait(uint32_t us) { delay = us; }

// Minimal synthetic descriptor. Bytes outside the checked fields are padding.
static void synthetic(uint8_t *ed) {
    memset(ed + 1, 0xff, 6);
    ed[8] = 0x61;
    ed[9] = 0xa9;
    ed[10] = fault == SIM_WRONG_MODEL ? 1 : 0xa1;
    ed[11] = 0x27;
    ed[12] = fault == SIM_NEW_EDID ? 99 : 42;
    ed[18] = 1;
    ed[19] = 4;
    ed[20] = fault == SIM_HDMI ? 0xb2 : 0xb5;
    ed[21] = 60;
    ed[22] = fault == SIM_BAD_SIZE ? 35 : 34;
    ed[54] = 1;
    ed[58] = fault == SIM_BAD_TIMING ? 0x70 : 0xf0;
    ed[59] = 0x70;
    ed[61] = 0x80;
    ed[93] = 0xfc;
    memcpy(ed + 95, "Mi Monitor\n  ", 13);
    if (fault == SIM_BAD_NAME)
        ed[95] = 'X';
    for (int i = 0; i < 127; i++)
        ed[127] -= ed[i];
    if (fault == SIM_BAD_EDID)
        ed[127] ^= 1;
}
int bus_send(const Bus *bus, uint8_t *q, uint32_t n) {
    assert(bus->service == value);
    assert(checksum(q, n, 0x6e ^ 0x51) == 0);
    if (n == 4 || n == 5) {
        static const uint8_t allowed[] = {0x10, 0x12, 0x14, 0x16, 0x18, 0x1a, 0x60,
                                          0x62, 0xc8, 0xca, 0xcc, 0xdc, 0xdf};
        if (n == 4)
            assert(q[0] == 0x82 && q[1] == 1 && memchr(allowed, q[2], sizeof allowed));
        else
            assert(q[0] == 0x83 && q[1] == 0xf3);
        if (fault == SIM_PREPARE && delay == 80000)
            return -1;
        queries++;
        unread++;
        memcpy(request, q, n);
        delay = 0;
        return 0;
    }
    // Any extra Set, an unexpected command or a missing wait fails the test.
    assert(unread == 1 && !memcmp(request, "\x82\x01\x10\xac", 4) && delay == 50000);
    assert(n == 6 && !memcmp(q, "\x84\x03\x04\x00\x01\xbd", 6));
    resets++;
    unread = 0;
    delay = 0;
    if (fault == SIM_RECOVERED) {
        value[0x10] = 80;
        value[0x62] = 50;
    }
    if (fault == SIM_NEW_INPUT)
        value[0x60] = 17;
    return fault == SIM_UNCERTAIN ? -1 : 0;
}
int bus_read(const Bus *bus, uint32_t chip, uint32_t off, uint8_t *r, uint32_t n) {
    assert(bus->service == value && (off == 0 || off == 0x51));
    memset(r, 0, n);
    unread = 0;
    if (chip == 0x50) {
        assert(n == 128 && off == 0);
        if (fault == SIM_FAILED_READ)
            return -1;
        synthetic(r);
        return 0;
    }
    assert(chip == 0x37);
    r[0] = 0x6e;
    if (fault == SIM_NULL ||
        (fault == SIM_TRANSIENT && request[1] == 1 && request[2] == 0x62 && staleGets++ < 3) ||
        (fault == SIM_TRANSIENT && request[1] == 0xf3 && request[3] == 96 && staleCaps++ < 3)) {
        r[1] = 0x80;
        r[2] = 0xbe;
        return 0;
    }
    if (request[1] == 1) {
        assert(n == 12);
        int f = request[2], v = value[f];
        if (f == 0xc8 && fault == SIM_CHIP)
            v++;
        if (f == 0x60 && fault == SIM_INPUT)
            v = 17;
        if (f == 0xca && fault == SIM_LOCKED)
            v = 1;
        if (f == 0xca && fault == SIM_BAD_MENU)
            v = 3;
        if (f == 0xdf && fault == SIM_VERSION)
            v = 0x202;
        if (f == 0x10 && fault == SIM_RANGE)
            v = 101;
        r[1] = 0x88;
        r[2] = 2;
        r[4] = f;
        r[7] = f == 0xca ? 2 : 100;
        r[8] = v >> 8;
        r[9] = v & 255;
        if (fault == SIM_FEATURE)
            r[4] ^= 1;
        r[10] = checksum(r, 10, 0x50);
        if (fault == SIM_CHECKSUM)
            r[10] ^= 1;
    } else {
        assert(n == 38 && request[1] == 0xf3);
        int p = request[2] * 256 + request[3];
        assert(p < (int)sizeof advertised);
        int len = (int)sizeof(advertised) - 1 - p;
        if (len > 32)
            len = 32;
        if (fault == SIM_EMPTY_CAPS)
            len = 0;
        r[2] = 0xe3;
        r[3] = p >> 8;
        r[4] = p & 255;
        memcpy(r + 5, advertised + p, len);
        if (fault == SIM_FIRMWARE && p == 192)
            r[6] ^= 1;
        if (fault == SIM_WRONG_OFFSET)
            r[4] ^= 1;
        if (fault == SIM_TRAILING && len == 0) {
            len = 2;
            r[6] = 'x';
        }
        r[1] = 0x80 | (3 + len);
        if (fault == SIM_OVERSIZE && p == 96)
            r[1] = 0xff;
        r[5 + len] = checksum(r, 5 + len, 0x50);
    }
    return 0;
}
