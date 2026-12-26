// language: Objective-C++, file: Process.mm, target: Discord iOS 18
#import <Foundation/Foundation.h>
#include "Process.h"
#include <vector>
#include <cmath>

static const double kPi = 3.14159265358979323846;
static const int kEqBands = 10;
static const double kEqFreqs[kEqBands] = {80,120,250,500,1000,2000,4000,6000,10000,12000};

struct Biquad {
    float b0=1, b1=0, b2=0, a1=0, a2=0;
    float z1=0, z2=0;
    void reset() { z1 = z2 = 0; }

    void set_peaking(double fs, double f0, double q, double gain_db) {
        double A = std::pow(10.0, gain_db / 40.0);
        double w0 = 2.0 * kPi * f0 / fs;
        double cw = std::cos(w0);
        double alpha = std::sin(w0) / (2.0 * q);
        double a0 = 1.0 + alpha / A;
        double b0n = 1.0 + alpha * A;
        double b1n = -2.0 * cw;
        double b2n = 1.0 - alpha * A;
        double a1n = -2.0 * cw;
        double a2n = 1.0 - alpha / A;
        b0 = (float)(b0n/a0); b1 = (float)(b1n/a0); b2 = (float)(b2n/a0);
        a1 = (float)(a1n/a0); a2 = (float)(a2n/a0);
    }

    void set_lowshelf(double fs, double f0, double gain_db) {
        double A = std::pow(10.0, gain_db / 40.0);
        double w0 = 2.0 * kPi * f0 / fs;
        double cw = std::cos(w0);
        double sw = std::sin(w0);
        double alpha = sw / 2.0 * std::sqrt(2.0);
        double t = 2.0 * std::sqrt(A) * alpha;
        double a0 = (A+1) + (A-1)*cw + t;
        double b0n = A*((A+1) - (A-1)*cw + t);
        double b1n = 2*A*((A-1) - (A+1)*cw);
        double b2n = A*((A+1) - (A-1)*cw - t);
        double a1n = -2*((A-1) + (A+1)*cw);
        double a2n = (A+1) + (A-1)*cw - t;
        b0 = (float)(b0n/a0); b1 = (float)(b1n/a0); b2 = (float)(b2n/a0);
        a1 = (float)(a1n/a0); a2 = (float)(a2n/a0);
    }

    void set_highshelf(double fs, double f0, double gain_db) {
        double A = std::pow(10.0, gain_db / 40.0);
        double w0 = 2.0 * kPi * f0 / fs;
        double cw = std::cos(w0);
        double sw = std::sin(w0);
        double alpha = sw / 2.0 * std::sqrt(2.0);
        double t = 2.0 * std::sqrt(A) * alpha;
        double a0 = (A+1) - (A-1)*cw + t;
        double b0n = A*((A+1) + (A-1)*cw + t);
        double b1n = -2*A*((A-1) + (A+1)*cw);
        double b2n = A*((A+1) + (A-1)*cw - t);
        double a1n = 2*((A-1) - (A+1)*cw);
        double a2n = (A+1) - (A-1)*cw - t;
        b0 = (float)(b0n/a0); b1 = (float)(b1n/a0); b2 = (float)(b2n/a0);
        a1 = (float)(a1n/a0); a2 = (float)(a2n/a0);
    }

    inline float process(float x) {
        float y = b0 * x + z1;
        z1 = b1 * x - a1 * y + z2;
        z2 = b2 * x - a2 * y;
        return y;
    }
};

struct Comb {
    std::vector<float> buf;
    size_t idx = 0;
    float feedback = 0.7f;
    float damp = 0.2f;
    float store = 0;
    void init(size_t n) { buf.assign(n, 0.0f); idx = 0; store = 0; }
    inline float process(float x) {
        float y = buf[idx];
        store = y * (1.0f - damp) + store * damp;
        buf[idx] = x + store * feedback;
        if (++idx >= buf.size()) idx = 0;
        return y;
    }
};

struct Allpass {
    std::vector<float> buf;
    size_t idx = 0;
    float g = 0.5f;
    void init(size_t n) { buf.assign(n, 0.0f); idx = 0; }
    inline float process(float x) {
        float y = buf[idx];
        float out = -x + y;
        buf[idx] = x + y * g;
        if (++idx >= buf.size()) idx = 0;
        return out;
    }
};

struct Reverb {
    Comb comb[4];
    Allpass ap[2];
    bool inited = false;
    void init(double sr) {
        double s = sr / 44100.0;
        static const int cl[4] = {1557, 1617, 1491, 1422};
        static const int al[2] = {225, 556};
        for (int i = 0; i < 4; i++) comb[i].init((size_t)(cl[i] * s));
        for (int i = 0; i < 2; i++) ap[i].init((size_t)(al[i] * s));
        inited = true;
    }
    inline float process(float x, float wet) {
        if (wet <= 0.0001f) return x;
        float sum = 0;
        for (int i = 0; i < 4; i++) sum += comb[i].process(x);
        sum *= 0.25f;
        for (int i = 0; i < 2; i++) sum = ap[i].process(sum);
        return x * (1.0f - wet) + sum * wet;
    }
    void set_room(float room) {
        float fb = 0.7f + room * 0.2f;
        if (fb > 0.92f) fb = 0.92f;
        for (int i = 0; i < 4; i++) comb[i].feedback = fb;
    }
};

DTSettings g_dt;

struct ChannelState {
    Biquad eq[kEqBands];
    Reverb rev;
};
static ChannelState g_ch[2];
static bool g_inited = false;
static double g_sr = 48000.0;

static constexpr size_t kMusicCap = 48000 * 8;
static float g_music_buf[kMusicCap];
static std::atomic<uint32_t> g_music_w{0};
static std::atomic<uint32_t> g_music_r{0};

static void dt_apply_eq() {
    for (int c = 0; c < 2; c++) {
        for (int i = 0; i < kEqBands; i++) {
            float gain = g_dt.eq[i].load(std::memory_order_relaxed);
            if (i == 0) g_ch[c].eq[i].set_lowshelf(g_sr, 80.0, gain);
            else if (i == kEqBands - 1) g_ch[c].eq[i].set_highshelf(g_sr, 12000.0, gain);
            else g_ch[c].eq[i].set_peaking(g_sr, kEqFreqs[i], 1.2, gain);
        }
    }
}

extern "C" void dt_init(double sample_rate) {
    g_sr = sample_rate > 0 ? sample_rate : 48000.0;
    for (int c = 0; c < 2; c++) {
        for (int b = 0; b < kEqBands; b++) g_ch[c].eq[b].reset();
        g_ch[c].rev.init(g_sr);
    }
    dt_apply_eq();
    g_inited = true;
}

extern "C" void dt_reload_settings(void) {
    @autoreleasepool {
        NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:@"com.janicord.discordtweak"];
        id v;
        v = [d objectForKey:@"enabled"];      g_dt.enabled.store(v ? [d boolForKey:@"enabled"] : true);
        v = [d objectForKey:@"master"];       g_dt.master.store(v ? [d floatForKey:@"master"] : 1.0f);
        v = [d objectForKey:@"preamp"];       g_dt.preamp.store(v ? [d floatForKey:@"preamp"] : 1.0f);
        v = [d objectForKey:@"reverb"];       g_dt.reverb_wet.store(v ? [d floatForKey:@"reverb"] : 0.0f);
        v = [d objectForKey:@"room"];         g_dt.reverb_room.store(v ? [d floatForKey:@"room"] : 0.5f);
        v = [d objectForKey:@"music_volume"]; g_dt.music_volume.store(v ? [d floatForKey:@"music_volume"] : 1.0f);
        for (int i = 0; i < kEqBands; i++) {
            NSString *k = [NSString stringWithFormat:@"eq%d", i];
            v = [d objectForKey:k];
            g_dt.eq[i].store(v ? [d floatForKey:k] : 0.0f);
        }
        if (g_inited) dt_apply_eq();
    }
}

static inline float dt_music_pop(void) {
    uint32_t r = g_music_r.load(std::memory_order_relaxed);
    uint32_t w = g_music_w.load(std::memory_order_acquire);
    if (r == w) return 0.0f;
    float v = g_music_buf[r];
    g_music_r.store((r + 1) % kMusicCap, std::memory_order_release);
    return v;
}

extern "C" void dt_music_write_mono(const float *pcm, uint32_t frames) {
    if (!pcm || frames == 0) return;
    for (uint32_t i = 0; i < frames; i++) {
        uint32_t w = g_music_w.load(std::memory_order_relaxed);
        uint32_t next = (w + 1) % kMusicCap;
        uint32_t r = g_music_r.load(std::memory_order_acquire);
        if (next == r) break;
        g_music_buf[w] = pcm[i];
        g_music_w.store(next, std::memory_order_release);
    }
}

extern "C" void dt_process_abl(AudioBufferList *abl, uint32_t frames, double sample_rate) {
    if (!abl || frames == 0) return;
    if (!g_dt.enabled.load(std::memory_order_relaxed)) return;
    if (!g_inited) dt_init(sample_rate);
    else if (std::fabs(sample_rate - g_sr) > 1.0) dt_init(sample_rate);

    const float pre    = g_dt.preamp.load(std::memory_order_relaxed);
    const float master = g_dt.master.load(std::memory_order_relaxed);
    const float wet    = g_dt.reverb_wet.load(std::memory_order_relaxed);
    const float room   = g_dt.reverb_room.load(std::memory_order_relaxed);
    const float mvol   = g_dt.music_volume.load(std::memory_order_relaxed);

    for (int c = 0; c < 2; c++) g_ch[c].rev.set_room(room);

    if (abl->mNumberBuffers >= 2) {
        float *L = nullptr, *R = nullptr;
        for (uint32_t b = 0; b < abl->mNumberBuffers; b++) {
            AudioBuffer *ab = &abl->mBuffers[b];
            if (!ab->mData || ab->mDataByteSize < frames * sizeof(float)) continue;
            if (!L) L = (float *)ab->mData;
            else if (!R) R = (float *)ab->mData;
        }
        if (!L) return;
        for (uint32_t i = 0; i < frames; i++) {
            float m = dt_music_pop() * mvol;
            float x = L[i] * pre + m;
            for (int b = 0; b < kEqBands; b++) x = g_ch[0].eq[b].process(x);
            x = g_ch[0].rev.process(x, wet);
            x = x / (1.0f + std::fabs(x));
            L[i] = x * master;
            if (R) {
                float y = R[i] * pre + m;
                for (int b = 0; b < kEqBands; b++) y = g_ch[1].eq[b].process(y);
                y = g_ch[1].rev.process(y, wet);
                y = y / (1.0f + std::fabs(y));
                R[i] = y * master;
            }
        }
    } else if (abl->mNumberBuffers == 1) {
        AudioBuffer *ab = &abl->mBuffers[0];
        if (!ab->mData || ab->mDataByteSize < frames * sizeof(float)) return;
        float *inter = (float *)ab->mData;
        int ch = (int)ab->mNumberChannels;
        if (ch < 1) return;
        for (uint32_t i = 0; i < frames; i++) {
            float m = dt_music_pop() * mvol;
            if (ch == 1) {
                float x = inter[i] * pre + m;
                for (int b = 0; b < kEqBands; b++) x = g_ch[0].eq[b].process(x);
                x = g_ch[0].rev.process(x, wet);
                x = x / (1.0f + std::fabs(x));
                inter[i] = x * master;
            } else {
                float *L = &inter[i * ch];
                float *R = &inter[i * ch + 1];
                float x = L[0] * pre + m;
                for (int b = 0; b < kEqBands; b++) x = g_ch[0].eq[b].process(x);
                x = g_ch[0].rev.process(x, wet);
                x = x / (1.0f + std::fabs(x));
                L[0] = x * master;
                float y = R[0] * pre + m;
                for (int b = 0; b < kEqBands; b++) y = g_ch[1].eq[b].process(y);
                y = g_ch[1].rev.process(y, wet);
                y = y / (1.0f + std::fabs(y));
                R[0] = y * master;
            }
        }
    }
}
