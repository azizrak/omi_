#include "talor_status_led.h"
#include "battery.h"
#include "lib/core/led.h"
#include "lib/core/settings.h"
#include "lib/core/transport.h"
#include <zephyr/bluetooth/conn.h>

void talor_status_led_update(void)
{
    static bool was_connected;
    struct bt_conn *conn = get_current_connection_ref();
    bool connected = conn != NULL;
    bool streaming = transport_audio_streaming(conn);
    if (conn) {
        bt_conn_unref(conn);
    }
    struct talor_rgb rgb = talor_led_color(streaming, connected && !was_connected, battery_charging_active(),
                                          app_settings_get_dim_ratio());
    was_connected = connected;
    set_led_pwm(LED_RED, rgb.red);
    set_led_pwm(LED_GREEN, rgb.green);
    set_led_pwm(LED_BLUE, rgb.blue);
}
