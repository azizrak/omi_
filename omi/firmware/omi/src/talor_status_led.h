#ifndef TALOR_STATUS_LED_H
#define TALOR_STATUS_LED_H
#include <stdbool.h>
#include <stdint.h>

struct talor_rgb {
    uint8_t red;
    uint8_t green;
    uint8_t blue;
};

/* Battery and stream state are sampled in the main loop; brightness is the saved 0–100% setting. */
static inline struct talor_rgb talor_led_color(bool streaming, bool newly_connected, bool charging, uint8_t brightness)
{
    uint8_t level = ((brightness > 100U ? 100U : brightness) * 16U + 50U) / 100U;
    if (streaming) {
        return (struct talor_rgb){.green = level};
    }
    if (newly_connected) {
        return (struct talor_rgb){.blue = level};
    }
    if (charging) {
        return (struct talor_rgb){.red = level, .green = (level + 2U) / 4U};
    }
    return (struct talor_rgb){0};
}
void talor_status_led_update(void);
#endif
