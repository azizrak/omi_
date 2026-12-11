#include "Audio.h"
#include "whisper.h"
#include "opus.h"
#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>

void *talor_model_open(const char *path) {
    auto params = whisper_context_default_params();
    params.use_gpu = false;
    return whisper_init_from_file_with_params(path, params);
}

void talor_model_close(void *model) { whisper_free(static_cast<whisper_context *>(model)); }

char *talor_transcribe(void *model, const float *samples, int count, const char *language) {
    auto *ctx = static_cast<whisper_context *>(model);
    auto p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    p.n_threads = std::clamp(std::thread::hardware_concurrency(), 1u, 5u);
    p.language = language;
    p.translate = false;
    p.no_context = true;
    p.no_timestamps = true;
    p.print_progress = p.print_realtime = p.print_timestamps = false;
    p.suppress_nst = true;
    if (whisper_full(ctx, p, samples, count) != 0) return nullptr;
    std::string result;
    for (int i = 0; i < whisper_full_n_segments(ctx); ++i) {
        result += whisper_full_get_segment_text(ctx, i);
    }
    return strdup(result.c_str());
}

void talor_free_text(char *text) { free(text); }
void *talor_decoder_open(void) {
    int error = 0;
    return opus_decoder_create(16000, 1, &error);
}
void talor_decoder_close(void *decoder) { opus_decoder_destroy(static_cast<OpusDecoder *>(decoder)); }
int talor_decode(void *decoder, const uint8_t *packet, int count, float *samples, int capacity) {
    return opus_decode_float(static_cast<OpusDecoder *>(decoder), packet, count, samples, capacity, 0);
}
