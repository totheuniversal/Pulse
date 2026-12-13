#include "SensorBridge.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>

// MARK: - IOReport

// libIOReport ships with macOS but has no public header, so it is loaded by name.
typedef struct {
    CFMutableDictionaryRef (*copyChannelsInGroup)(CFStringRef, CFStringRef, uint64_t, uint64_t, uint64_t);
    CFTypeRef (*createSubscription)(void *, CFMutableDictionaryRef, CFMutableDictionaryRef *, uint64_t, CFTypeRef);
    CFDictionaryRef (*createSamples)(CFTypeRef, CFMutableDictionaryRef, CFTypeRef);
    CFStringRef (*channelName)(CFDictionaryRef);
    int64_t (*integerValue)(CFDictionaryRef, int);

    CFTypeRef subscription;
    CFMutableDictionaryRef channels;
} Telemetry;

static const CFStringRef kChannelsKey = CFSTR("IOReportChannels");

static const char kAperf[] = "MSR_IA32_ACNT ";
static const char kMperf[] = "MSR_IA32_MCNT ";
static const char kGuaranteed[] = "MSR_IA32_HWP_CAP_GUARANTEED_FREQ ";
static const char kEnergy[] = "MSR_IA32_PKG_ENERGY_STATUS";
static const char kPowerUnit[] = "MSR_IA32_PKG_POWER_SKU_UNIT";

/// Returns the core index when `name` is `prefix` followed by a number, otherwise -1.
static int coreIndex(const char *name, const char *prefix) {
    size_t length = strlen(prefix);
    return strncmp(name, prefix, length) == 0 ? atoi(name + length) : -1;
}

static bool isWanted(const char *name) {
    return coreIndex(name, kAperf) >= 0 || coreIndex(name, kMperf) >= 0 || coreIndex(name, kGuaranteed) >= 0
        || strcmp(name, kEnergy) == 0 || strcmp(name, kPowerUnit) == 0;
}

static bool copyName(const Telemetry *t, CFDictionaryRef channel, char *buffer, CFIndex size) {
    CFStringRef name = t->channelName(channel);
    return name && CFStringGetCString(name, buffer, size, kCFStringEncodingUTF8);
}

static bool openTelemetry(Telemetry *t) {
    void *library = dlopen("/usr/lib/libIOReport.dylib", RTLD_LAZY);
    if (!library) return false;

    t->copyChannelsInGroup = dlsym(library, "IOReportCopyChannelsInGroup");
    t->createSubscription = dlsym(library, "IOReportCreateSubscription");
    t->createSamples = dlsym(library, "IOReportCreateSamples");
    t->channelName = dlsym(library, "IOReportChannelGetChannelName");
    t->integerValue = dlsym(library, "IOReportSimpleGetIntegerValue");
    if (!t->copyChannelsInGroup || !t->createSubscription || !t->createSamples || !t->channelName
        || !t->integerValue) return false;

    CFMutableDictionaryRef group = t->copyChannelsInGroup(CFSTR("pmtelemetry_cpu"), CFSTR("msr"), 0, 0, 0);
    if (!group) return false;

    // Subscribe only to the registers that are used, which keeps each reading cheap.
    CFArrayRef all = CFDictionaryGetValue(group, kChannelsKey);
    CFMutableArrayRef wanted = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0; all && i < CFArrayGetCount(all); i++) {
        CFDictionaryRef channel = CFArrayGetValueAtIndex(all, i);
        char name[96];
        if (copyName(t, channel, name, sizeof name) && isWanted(name)) CFArrayAppendValue(wanted, channel);
    }
    bool found = CFArrayGetCount(wanted) > 0;
    CFDictionarySetValue(group, kChannelsKey, wanted);
    CFRelease(wanted);

    if (found) t->subscription = t->createSubscription(NULL, group, &t->channels, 0, NULL);
    CFRelease(group);
    return t->subscription && t->channels;
}

bool PulseReadMSRs(uint64_t *aperf, uint64_t *mperf, int64_t *guaranteedMHz, int capacity,
                   PulseMSRReading *out) {
    static Telemetry telemetry;
    static bool opened, available;
    if (!opened) {
        opened = true;
        available = openTelemetry(&telemetry);
    }
    if (!available) return false;

    CFDictionaryRef sample = telemetry.createSamples(telemetry.subscription, telemetry.channels, NULL);
    if (!sample) return false;

    *out = (PulseMSRReading){0};
    CFArrayRef channels = CFDictionaryGetValue(sample, kChannelsKey);
    for (CFIndex i = 0; channels && i < CFArrayGetCount(channels); i++) {
        CFDictionaryRef channel = CFArrayGetValueAtIndex(channels, i);
        char name[96];
        if (!copyName(&telemetry, channel, name, sizeof name)) continue;
        int64_t value = telemetry.integerValue(channel, 0);

        int core;
        if ((core = coreIndex(name, kAperf)) >= 0) {
            if (core >= capacity) continue;
            aperf[core] = (uint64_t)value;
            if (core + 1 > out->coreCount) out->coreCount = core + 1;
        } else if ((core = coreIndex(name, kMperf)) >= 0) {
            if (core < capacity) mperf[core] = (uint64_t)value;
        } else if ((core = coreIndex(name, kGuaranteed)) >= 0) {
            if (core < capacity) guaranteedMHz[core] = value;
        } else if (strcmp(name, kEnergy) == 0) {
            out->packageEnergy = (uint32_t)value;
        } else if (strcmp(name, kPowerUnit) == 0) {
            out->powerUnit = (uint32_t)value;
        }
    }
    CFRelease(sample);
    return out->coreCount > 0;
}

// MARK: - SMC

typedef struct {
    uint32_t key;
    uint8_t version[6];
    uint16_t limitVersion, limitLength;
    uint32_t limits[3];
    struct {
        uint32_t size, type;
        uint8_t attributes;
    } info;
    uint8_t result, status, command;
    uint32_t index;
    uint8_t bytes[32];
} SMCMessage;

_Static_assert(sizeof(SMCMessage) == 80, "AppleSMC expects an 80-byte message");

enum { kSMCCall = 2, kSMCReadBytes = 5, kSMCReadKeyInfo = 9 };

static io_connect_t openSMC(void) {
    io_connect_t connection = IO_OBJECT_NULL;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (service) {
        IOServiceOpen(service, mach_task_self(), 0, &connection);
        IOObjectRelease(service);
    }
    return connection;
}

static bool callSMC(io_connect_t connection, const SMCMessage *in, SMCMessage *out) {
    size_t size = sizeof *out;
    return IOConnectCallStructMethod(connection, kSMCCall, in, sizeof *in, out, &size) == KERN_SUCCESS
        && out->result == 0;
}

static uint32_t fourCC(const char *text) {
    return (uint32_t)text[0] << 24 | (uint32_t)text[1] << 16 | (uint32_t)text[2] << 8 | (uint32_t)text[3];
}

static bool readTemperature(io_connect_t connection, const char *key, double *celsius) {
    SMCMessage request = {.key = fourCC(key), .command = kSMCReadKeyInfo}, reply = {0};
    if (!callSMC(connection, &request, &reply)) return false;
    request.info.size = reply.info.size;
    const uint32_t type = reply.info.type;
    request.command = kSMCReadBytes;
    if (!callSMC(connection, &request, &reply)) return false;

    double value;
    if (type == fourCC("sp78")) {
        value = (int16_t)(reply.bytes[0] << 8 | reply.bytes[1]) / 256.0;
    } else if (type == fourCC("flt ")) {
        float raw;
        memcpy(&raw, reply.bytes, sizeof raw);
        value = raw;
    } else {
        return false;
    }
    if (value <= 0 || value >= 130) return false;
    *celsius = value;
    return true;
}

bool PulseReadCPUTemperature(double *celsius) {
    static const char *const keys[] = {"TC0P", "TC0D", "TC0E", "TC0F", "TCAD", "TCXC", "TC0C", "TC1C",
                                       "TC2C", "TC3C", "TC4C", "TC5C", "TC6C", "TC7C", "TC8C", "TC9C"};
    static io_connect_t connection;
    static bool opened;
    if (!opened) {
        opened = true;
        connection = openSMC();
    }
    if (!connection) return false;

    bool found = false;
    double hottest = 0;
    for (size_t i = 0; i < sizeof keys / sizeof *keys; i++) {
        double value;
        if (readTemperature(connection, keys[i], &value)) {
            found = true;
            if (value > hottest) hottest = value;
        }
    }
    if (found) *celsius = hottest;
    return found;
}
