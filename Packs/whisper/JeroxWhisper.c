#include <stddef.h>
#include <stdint.h>
#include <whisper/whisper.h>

// whisper.cpp behind plain C calls, so the app looks them up by name and never links the library.

void *jerox_whisper_load(const char *path) {
    return whisper_init_from_file_with_params(path, whisper_context_default_params());
}

void jerox_whisper_free(void *ctx) { whisper_free(ctx); }

// Returns the number of segments, or -1 on failure.
int32_t jerox_whisper_run(void *ctx, const float *samples, int32_t count, const char *language, int32_t timestamps, int32_t threads) {
    struct whisper_full_params params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    params.print_progress = false;
    params.print_realtime = false;
    params.print_timestamps = false;
    params.print_special = false;
    params.no_timestamps = !timestamps;
    params.suppress_blank = true;
    params.n_threads = threads;
    params.language = language;
    return whisper_full(ctx, params, samples, count) == 0 ? whisper_full_n_segments(ctx) : -1;
}

// Times are in hundredths of a second.
const char *jerox_whisper_segment(void *ctx, int32_t index, int64_t *start, int64_t *end) {
    *start = whisper_full_get_segment_t0(ctx, index);
    *end = whisper_full_get_segment_t1(ctx, index);
    return whisper_full_get_segment_text(ctx, index);
}
