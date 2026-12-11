#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <opus.h>

// Read raw 16 kHz mono PCM from stdin and write length-prefixed CV1-size frames.
int main(void) {
    int error = 0;
    OpusEncoder *encoder = opus_encoder_create(16000, 1, OPUS_APPLICATION_RESTRICTED_LOWDELAY, &error);
    if (!encoder || opus_encoder_ctl(encoder, OPUS_SET_BITRATE(32000)) != OPUS_OK) return 1;
    int16_t samples[320];
    uint8_t packet[1275];
    size_t count;
    while ((count = fread(samples, sizeof(*samples), 320, stdin)) > 0) {
        memset(samples + count, 0, (320 - count) * sizeof(*samples));
        int length = opus_encode(encoder, samples, 320, packet, sizeof(packet));
        if (length <= 0) return 1;
        fputc(length & 255, stdout);
        fputc(length >> 8, stdout);
        if (fwrite(packet, 1, length, stdout) != (size_t)length) return 1;
    }
    opus_encoder_destroy(encoder);
    return ferror(stdin) || ferror(stdout);
}
