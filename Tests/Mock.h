#pragma once
#include "../Sources/Reader.h"

typedef enum {
    SIM_OK,
    SIM_ABSENT,
    SIM_MULTIPLE,
    SIM_BAD_EDID,
    SIM_WRONG_MODEL,
    SIM_HDMI,
    SIM_BAD_SIZE,
    SIM_BAD_TIMING,
    SIM_BAD_NAME,
    SIM_INPUT,
    SIM_CHIP,
    SIM_FIRMWARE,
    SIM_NULL,
    SIM_CHECKSUM,
    SIM_FEATURE,
    SIM_OVERSIZE,
    SIM_LOCKED,
    SIM_VERSION,
    SIM_RANGE,
    SIM_TRANSIENT,
    SIM_NO_EFFECT,
    SIM_RECOVERED,
    SIM_UNCERTAIN,
    SIM_DISCONNECT,
    SIM_NEW_INPUT,
    SIM_PREPARE,
    SIM_SWAP_IN_GAP,
    SIM_NEW_EDID,
    SIM_NEW_SERVICE,
    SIM_WRONG_OFFSET,
    SIM_EMPTY_CAPS,
    SIM_TRAILING,
    SIM_FAILED_READ,
    SIM_BAD_MENU,
    SIM_SERVICE_LOST
} Fault;

void mock_setup(void);
void mock_sim(Fault n);
void mock_level(int32_t n);
int32_t mock_resets(void);
int32_t mock_queries(void);
