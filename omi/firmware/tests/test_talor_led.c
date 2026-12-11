#include <assert.h>
#include "../omi/src/talor_status_led.h"

int main(void)
{
    for (int flags = 0; flags < 8; ++flags) {
        bool recording = flags & 1, connected_edge = flags & 2, charging = flags & 4;
        struct talor_rgb c = talor_led_color(recording, connected_edge, charging, 50);
        assert(c.red == (!recording && !connected_edge && charging ? 8 : 0));
        assert(c.green == (recording ? 8 : !connected_edge && charging ? 2 : 0));
        assert(c.blue == (!recording && connected_edge ? 8 : 0));
        c = talor_led_color(recording, connected_edge, charging, 0);
        assert(c.red == 0 && c.green == 0 && c.blue == 0);
    }
    assert(talor_led_color(true, false, false, 255).green == 16);
    return 0;
}
