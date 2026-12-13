#ifndef SensorBridge_h
#define SensorBridge_h

#include <stdbool.h>
#include <stdint.h>

/// One reading of the Intel performance MSRs. The per-core buffers are owned by the caller.
typedef struct {
    int coreCount;          ///< Logical cores that returned counters.
    uint32_t packageEnergy; ///< MSR_PKG_ENERGY_STATUS. Wraps at 32 bits.
    uint32_t powerUnit;     ///< MSR_RAPL_POWER_UNIT. Bits 12:8 hold the energy unit.
} PulseMSRReading;

/// Reads APERF, MPERF and the HWP guaranteed frequency (MHz) for every logical core, through the
/// telemetry driver that ships with macOS. No root access or extra kext is needed.
/// Returns false when this Mac has no such driver. Not thread-safe: call it from one queue.
bool PulseReadMSRs(uint64_t *aperf, uint64_t *mperf, int64_t *guaranteedMHz, int capacity,
                   PulseMSRReading *out);

/// Reads the hottest CPU temperature the SMC publishes, in °C.
/// Returns false when the SMC has no CPU temperature key.
bool PulseReadCPUTemperature(double *celsius);

#endif
