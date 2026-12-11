#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
void *talor_model_open(const char *path);
void talor_model_close(void *model);
char *talor_transcribe(void *model, const float *samples, int count, const char *language);
void talor_free_text(char *text);
void *talor_decoder_open(void);
void talor_decoder_close(void *decoder);
int talor_decode(void *decoder, const uint8_t *packet, int count, float *samples, int capacity);
#ifdef __cplusplus
}
#endif
