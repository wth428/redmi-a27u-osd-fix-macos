// A single supported display profile. EDID bytes stay inside a live session.
// The only Set VCP packet is the literal Restore Factory Defaults in rk_reset.
#include "Reader.h"
#include "Bus.h"
#include <stdlib.h>
#include <string.h>

struct RKSession {
    Bus bus;
    uint8_t edid[128];
    int verified, spent;
    RKState live;
};
static const char profile[] =
    "(vcp(02 04 05 08 10 12 14(04 05 08 0B) 16 18 1A 60( 11 12 0F 10) "
    "62 CC(02 0D) B0 D6(01 05) DF )prot(monitor)type(LCD)cmds(01 02 03 07 0C F3)"
    "mccs_ver(2.2a)asset_eep(64)mpu_ver(FW:        V1.0.14)model(Model:     Mi Monitor)mswhql(1))";

// Public model traits only. Manufacturing dates and serial fields vary by unit.
static int supported(const uint8_t *ed) {
    static const uint8_t model[12] = {0, 255, 255, 255, 255, 255, 255, 0, 0x61, 0xa9, 0xa1, 0x27};
    uint8_t sum = 0;
    for (int i = 0; i < 128; i++)
        sum += ed[i];
    if (sum || memcmp(model, ed, sizeof model) || ed[18] != 1 || ed[19] != 4 || ed[20] != 0xb5 ||
        ed[21] != 60 || ed[22] != 34)
        return 0;
    const uint8_t *d = ed + 54;
    int width = d[2] + ((d[4] >> 4) << 8), height = d[5] + ((d[7] >> 4) << 8);
    if (!(d[0] || d[1]) || width != 3840 || height != 2160)
        return 0;
    for (int p = 72; p <= 108; p += 18) {
        if (!ed[p] && !ed[p + 1] && !ed[p + 2] && ed[p + 3] == 0xfc && !ed[p + 4] &&
            !memcmp(ed + p + 5, "Mi Monitor\n  ", 13))
            return 1;
    }
    return 0;
}
void rk_close(RKSession *s) {
    if (!s)
        return;
    bus_close(&s->bus);
    free(s);
}
RKSession *rk_open(int32_t *error) {
    if (!error)
        return NULL;
    *error = RK_ABSENT;
    RKSession *s = calloc(1, sizeof *s);
    if (!s)
        return NULL;
    *error = bus_open(&s->bus);
    if (!*error) {
        if (bus_read(&s->bus, 0x50, 0, s->edid, 128))
            *error = RK_INCOMPLETE;
        else if (!supported(s->edid))
            *error = RK_MODEL;
    }
    if (*error) {
        rk_close(s);
        return NULL;
    }
    return s;
}
int32_t rk_same_target(const RKSession *a, const RKSession *b) {
    return a && b && a->bus.id == b->bus.id && !memcmp(a->edid, b->edid, 128);
}
static int same(const RKSession *s) {
    uint8_t now[128] = {0};
    return s && bus_current(&s->bus) && !bus_read(&s->bus, 0x50, 0, now, 128) &&
           !memcmp(s->edid, now, 128);
}
static uint8_t chk(const uint8_t *p, int n, uint8_t x) {
    for (int i = 0; i < n; i++)
        x ^= p[i];
    return x;
}
static int check_get(uint8_t f, const uint8_t *r) {
    if (r[0] != 0x6e || r[1] != 0x88 || r[2] != 2 || r[3] != 0 || r[4] != f || chk(r, 11, 0x50))
        return -1;
    int v = r[8] * 256 + r[9], m = r[6] * 256 + r[7];
    if ((f == 0x10 || f == 0x12 || f == 0x16 || f == 0x18 || f == 0x1a || f == 0x62) &&
        (m != 100 || v > 100))
        return -1;
    if (f == 0xca && (m != 2 || (v != 1 && v != 2)))
        return -1;
    return v;
}
static int ask(RKSession *s, uint8_t *q, int len, uint8_t *data, int n, int attempt) {
    if (chk(q, len, 0x51 ^ 0x6e) || !((len == 4 && q[0] == 0x82 && q[1] == 1 && n == 12) ||
                                      (len == 5 && q[0] == 0x83 && q[1] == 0xf3 && n == 38)))
        return -1;
    // Wait out an overlapping monitor read by another app. Only replay
    // standard Get VCP and capability queries. This path cannot Set a VCP.
    if (attempt == 3) {
        bus_wait(820000);
        if (!same(s))
            return -1;
    }
    bus_wait(attempt ? 180000 : 55000);
    for (int j = 0; j < 2; j++) {
        if (j)
            bus_wait(50000);
        if (bus_send(&s->bus, q, len))
            return -1;
    }
    bus_wait(100000);
    return bus_read(&s->bus, 0x37, attempt == 1 ? 0x51 : 0, data, n) ? -1 : 0;
}
static int get(RKSession *s, uint8_t f) {
    static const uint8_t allowed[] = {0x10, 0x12, 0x14, 0x16, 0x18, 0x1a, 0x60,
                                      0x62, 0xc8, 0xca, 0xcc, 0xdc, 0xdf};
    if (!memchr(allowed, f, sizeof allowed))
        return -1;
    uint8_t q[4] = {0x82, 1, f, 0xbc ^ f};
    for (int a = 0; a < 4; a++) {
        uint8_t r[12] = {0};
        int io = ask(s, q, 4, r, 12, a);
        if (!io) {
            int result = check_get(f, r);
            if (result >= 0)
                return result;
        }
    }
    return -1;
}
static int caps(RKSession *s) {
    int pos = 0, total = (int)sizeof(profile) - 1;
    for (int part = 0; part < 14; part++) {
        uint8_t q[5] = {0x83, 0xf3, (uint8_t)(pos >> 8), (uint8_t)pos, 0};
        q[4] = chk(q, 4, 0x51 ^ 0x6e);
        int found = 0;
        for (int a = 0; a < 4; a++) {
            uint8_t r[38] = {0};
            int io = ask(s, q, 5, r, 38, a);
            if (io)
                continue;
            int n = (r[1] & 127) + 3;
            if (n < 6 || n > 38 || r[0] != 0x6e || !(r[1] & 128) || r[2] != 0xe3 ||
                r[3] * 256 + r[4] != pos || chk(r, n, 0x50))
                continue;
            int sz = n - 6;
            if (!sz)
                return pos == total;
            for (int i = 0; i < sz; i++) {
                if (r[5 + i] == 0) {
                    if (pos != total)
                        return 0;
                    for (int j = i + 1; j < sz; j++)
                        if (r[5 + j])
                            return 0;
                    return 1;
                }
                if (pos >= total || (uint8_t)profile[pos] != r[5 + i])
                    return 0;
                pos++;
            }
            found = 1;
            break;
        }
        if (!found)
            return -1;
    }
    return -1;
}
int32_t rk_snapshot(RKSession *s, RKState *out) {
    if (!s || !out)
        return RK_ABSENT;
    s->verified = 0;
    if (!same(s))
        return RK_CHANGED;
    RKState r = {0};
    r.input = get(s, 0x60);
    if (r.input < 0)
        return RK_INCOMPLETE;
    if (r.input != 0x10)
        return RK_INPUT;
    int controller = get(s, 0xc8), version = get(s, 0xdf);
    if (controller < 0 || version < 0)
        return RK_INCOMPLETE;
    if (controller != 0x5605 || version != 0x0201)
        return RK_PROFILE;
    int exact = caps(s);
    if (exact != 1)
        return exact < 0 ? RK_INCOMPLETE : RK_PROFILE;
    r.menu = get(s, 0xca);
    r.brightness = get(s, 0x10);
    r.volume = get(s, 0x62);
    r.contrast = get(s, 0x12);
    r.preset = get(s, 0x14);
    r.red = get(s, 0x16);
    r.green = get(s, 0x18);
    r.blue = get(s, 0x1a);
    r.language = get(s, 0xcc);
    r.mode = get(s, 0xdc);
    if (r.menu < 0 || r.brightness < 0 || r.volume < 0 || r.contrast < 0 || r.preset < 0 || r.red < 0 ||
        r.green < 0 || r.blue < 0 || r.language < 0 || r.mode < 0)
        return RK_INCOMPLETE;
    if (!same(s) || get(s, 0x60) != r.input)
        return RK_CHANGED;
    s->live = r;
    s->verified = 1;
    *out = r;
    return 0;
}

// The read -> pause -> one Set order matches the successful case. The
// evidence does not establish that the preparatory query is necessary.
int32_t rk_reset(RKSession *s) {
    if (!s || !s->verified || s->spent || s->live.input != 0x10 || s->live.menu != 2)
        return RK_RESTRICTED;
    if (!same(s) || get(s, 0x60) != 0x10 || get(s, 0xca) != 2 || get(s, 0x10) != s->live.brightness ||
        get(s, 0x62) != s->live.volume || !same(s))
        return RK_CHANGED;
    uint8_t prime[] = {0x82, 0x01, 0x10, 0xac};
    uint8_t reset[] = {0x84, 0x03, 0x04, 0x00, 0x01, 0xbd};
    bus_wait(80000);
    if (bus_send(&s->bus, prime, sizeof prime))
        return RK_PREPARE;
    // Do not fetch the brightness reply between these two requests.
    bus_wait(50000);
    if (!bus_current(&s->bus))
        return RK_CHANGED;
    s->spent = 1;
    if (bus_send(&s->bus, reset, sizeof reset))
        return RK_UNCERTAIN;
    return 0;
}
