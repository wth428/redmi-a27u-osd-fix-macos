#include "Bus.h"
#include "Reader.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <unistd.h>

// Undocumented Apple Silicon IOAVService entry points. Keep all platform I/O here.
extern void *IOAVServiceCreateWithService(CFAllocatorRef, io_service_t);
extern IOReturn IOAVServiceReadI2C(void *, uint32_t, uint32_t, void *, uint32_t);
extern IOReturn IOAVServiceWriteI2C(void *, uint32_t, uint32_t, void *, uint32_t);

static int has_prop(io_registry_entry_t node, CFStringRef key, CFStringRef value) {
    CFTypeRef obj = IORegistryEntryCreateCFProperty(node, key, NULL, 0);
    int ok = obj && CFEqual(obj, value);
    if (obj)
        CFRelease(obj);
    return ok;
}

// Do not resolve a list of displays by index. Reject even a second unrelated
// external service. No DDC/CI packets are sent while enumerating the registry.
static int unique_external(io_registry_entry_t *found, uint64_t *id) {
    *found = 0;
    io_iterator_t it = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it))
        return RK_ABSENT;
    io_registry_entry_t node;
    int count = 0;
    while ((node = IOIteratorNext(it))) {
        if (has_prop(node, CFSTR("Location"), CFSTR("External"))) {
            if (++count == 1) {
                *found = node;
                continue;
            }
        }
        IOObjectRelease(node);
    }
    int complete = IOIteratorIsValid(it);
    IOObjectRelease(it);
    if (!*found)
        return RK_ABSENT;
    int error = 0;
    io_registry_entry_t parent = 0;
    if (count != 1)
        error = RK_MULTIPLE;
    else if (!complete || IORegistryEntryGetRegistryEntryID(*found, id) || !*id ||
             IORegistryEntryGetParentEntry(*found, kIOServicePlane, &parent))
        error = RK_CHANGED;
    else if (has_prop(parent, CFSTR("EPICProviderClass"), CFSTR("AppleDCPMCDP29XX")))
        error = RK_INPUT;
    if (parent)
        IOObjectRelease(parent);
    if (error) {
        IOObjectRelease(*found);
        *found = 0;
    }
    return error;
}
int bus_open(Bus *bus) {
    io_registry_entry_t node = 0;
    int error = unique_external(&node, &bus->id);
    if (error)
        return error;
    bus->service = IOAVServiceCreateWithService(NULL, node);
    IOObjectRelease(node);
    return bus->service ? 0 : RK_ABSENT;
}
void bus_close(Bus *bus) {
    if (bus->service)
        CFRelease(bus->service);
}
int bus_current(const Bus *bus) {
    io_registry_entry_t node = 0;
    uint64_t id = 0;
    if (unique_external(&node, &id))
        return 0;
    IOObjectRelease(node);
    return bus->id == id;
}
int bus_read(const Bus *bus, uint32_t address, uint32_t offset, uint8_t *data, uint32_t length) {
    return IOAVServiceReadI2C(bus->service, address, offset, data, length);
}
int bus_send(const Bus *bus, uint8_t *packet, uint32_t length) {
    return IOAVServiceWriteI2C(bus->service, 0x37, 0x51, packet, length);
}
void bus_wait(uint32_t microseconds) { usleep(microseconds); }
