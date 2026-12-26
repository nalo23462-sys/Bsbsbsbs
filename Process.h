// language: C++, file: Process.h, target: Discord iOS 18, arm64e
#pragma once
#include <AudioToolbox/AudioToolbox.h>
#include <atomic>
#include <cstdint>
#include <cstddef>

struct DTSettings {
    std::atomic<bool>  enabled{true};
    std::atomic<float> master{1.0f};
    std::atomic<float> preamp{1.0f};
    std::atomic<float> reverb_wet{0.0f};
    std::atomic<float> reverb_room{0.5f};
    std::atomic<float> music_volume{1.0f};
    std::atomic<float> eq[10];
    DTSettings() { for (auto &b : eq) b.store(0.0f); }
};

extern DTSettings g_dt;

#ifdef __cplusplus
extern "C" {
#endif
void dt_init(double sample_rate);
void dt_reload_settings(void);
void dt_process_abl(AudioBufferList *abl, uint32_t frames, double sample_rate);
void dt_music_write_mono(const float *pcm, uint32_t frames);
#ifdef __cplusplus
}
#endif
