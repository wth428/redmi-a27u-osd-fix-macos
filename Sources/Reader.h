#pragma once
#include <stdint.h>

typedef struct RKSession RKSession;
typedef struct {
    int32_t input, menu, brightness, volume, contrast, preset, red, green, blue, language, mode;
} RKState;

enum {
    RK_ABSENT = -1,
    RK_MULTIPLE = -2,
    RK_INPUT = -3,
    RK_PROFILE = -4,
    RK_INCOMPLETE = -5,
    RK_CHANGED = -6,
    RK_UNCERTAIN = -7,
    RK_RESTRICTED = -8,
    RK_PREPARE = -9,
    RK_MODEL = -10
};

RKSession *rk_open(int32_t *error);
void rk_close(RKSession *session);
int32_t rk_same_target(const RKSession *a, const RKSession *b);
int32_t rk_snapshot(RKSession *session, RKState *out);
int32_t rk_reset(RKSession *session);
