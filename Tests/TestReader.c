#include "Mock.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    int32_t error = 0;
    RKState r = {0};
    for (int i = SIM_ABSENT; i <= SIM_SERVICE_LOST; i++) {
        mock_setup();
        mock_sim((Fault)i);
        RKSession *s = rk_open(&error);
        assert(rk_reset(s) < 0 && !mock_resets());
        if (i <= SIM_BAD_NAME || i == SIM_FAILED_READ) {
            assert(!s && error < 0 && !mock_queries());
            continue;
        }
        assert(s && !error);
        int rc = rk_snapshot(s, &r);
        switch (i) {
        case SIM_LOCKED:
            assert(rc == 0 && r.menu == 1 && rk_reset(s) == RK_RESTRICTED && !mock_resets());
            break;
        case SIM_PREPARE:
        case SIM_SWAP_IN_GAP:
            assert(rc == 0 && rk_reset(s) == (i == SIM_PREPARE ? RK_PREPARE : RK_CHANGED) &&
                   !mock_resets());
            break;
        case SIM_TRANSIENT:
        case SIM_DISCONNECT:
        case SIM_NO_EFFECT:
        case SIM_UNCERTAIN:
        case SIM_NEW_INPUT:
        case SIM_RECOVERED:
        case SIM_NEW_EDID:
        case SIM_NEW_SERVICE:
            assert(rc == 0 && r.brightness == 35 && r.volume == 20 && !mock_resets());
            assert(rk_reset(s) == (i == SIM_UNCERTAIN ? RK_UNCERTAIN : 0));
            assert(mock_resets() == 1 && rk_reset(s) == RK_RESTRICTED);
            rk_snapshot(s, &r);
            assert(rk_reset(s) == RK_RESTRICTED && mock_resets() == 1);
            break;
        default:
            assert(rc < 0 && rk_reset(s) < 0 && !mock_resets());
        }
        rk_close(s);
    }
    mock_setup();
    RKSession *s = rk_open(&error);
    assert(s && rk_snapshot(s, &r) == 0);
    Fault stale[] = {SIM_NEW_EDID, SIM_NEW_SERVICE, SIM_INPUT, SIM_LOCKED, SIM_MULTIPLE, SIM_FAILED_READ};
    for (unsigned i = 0; i < sizeof stale / sizeof *stale; i++) {
        mock_sim(stale[i]);
        assert(rk_reset(s) == RK_CHANGED && !mock_resets());
    }
    mock_sim(SIM_OK);
    mock_level(36);
    assert(rk_reset(s) == RK_CHANGED && !mock_resets());
    rk_close(s);
    puts("PASS: model, transport, packet order, error handling, stale state and one Set only.");
}
