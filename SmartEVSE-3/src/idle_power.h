#pragma once
#include <stdint.h>

// Requires a continuous eligible interval; unsigned subtraction handles millis rollover.
class IdlePowerGate {
    bool tracking = false;
    uint32_t since = 0;
public:
    static constexpr uint32_t idleDelayMs = 60000;

    bool update(uint32_t now, bool eligible) {
        if (!eligible) {
            tracking = false;
            return false;
        }
        if (!tracking) {
            since = now;
            tracking = true;
        }
        return uint32_t(now - since) >= idleDelayMs;
    }
};
