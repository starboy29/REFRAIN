// Sound levels for the moving shapes. Runs on the audio thread: no locks, no allocation.
#include "Meter.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

#ifdef __APPLE__
#include <CoreAudio/CoreAudio.h>
#else   // just enough to test on other systems
typedef struct { uint32_t mNumberChannels, mDataByteSize; void *mData; } AudioBuffer;
typedef struct { uint32_t mNumberBuffers; AudioBuffer mBuffers[8]; } AudioBufferList;
#endif

#define PERCH_PAST 8        // steps of 2.5 ms, so a sound has 20 ms to rise

struct PerchMeter {
    double rate;
    _Atomic float level[PERCH_METER_BANDS];
    _Atomic float peak;
    _Atomic int32_t hits;
    _Atomic float hitPower;
    // Below: audio thread only.
    double b0[PERCH_METER_BANDS], a1[PERCH_METER_BANDS], a2[PERCH_METER_BANDS];
    double z1[PERCH_METER_BANDS], z2[PERCH_METER_BANDS];
    double envelope[PERCH_METER_BANDS], loudest[PERCH_METER_BANDS];
    // The equalizer.
    _Atomic float fine[PERCH_SPECTRUM_BANDS];
    float fb[PERCH_SPECTRUM_BANDS], f1[PERCH_SPECTRUM_BANDS], f2[PERCH_SPECTRUM_BANDS], tilt[PERCH_SPECTRUM_BANDS];
    float g1[PERCH_SPECTRUM_BANDS], g2[PERCH_SPECTRUM_BANDS], h1[PERCH_SPECTRUM_BANDS], h2[PERCH_SPECTRUM_BANDS], held[PERCH_SPECTRUM_BANDS];
    double top;
    // Drums: two low-pass filters in a row, and how loud their result was in the last few steps.
    double lb0, la1, la2, lz[4];
    double deep, deepTop, song;
    double past[PERCH_PAST];
    int place, fill, step;
    double sinceHit;
#ifdef __APPLE__
    AudioObjectID device;
    AudioDeviceIOProcID proc;
#endif
};

PerchMeter *perch_meter_create(double rate) {
    PerchMeter *m = calloc(1, sizeof *m);
    if (!m) return NULL;
    m->rate = rate > 0 ? rate : 48000;
    for (int i = 0; i < PERCH_METER_BANDS; i++) {
        double f = 50 * pow(240, (double)i / (PERCH_METER_BANDS - 1));   // 50 Hz to 12 kHz
        double w = 2 * M_PI * fmin(f, m->rate * 0.45) / m->rate;
        double alpha = sin(w) / (2 * 2.0), a0 = 1 + alpha;
        m->b0[i] = alpha / a0;
        m->a1[i] = -2 * cos(w) / a0;
        m->a2[i] = (1 - alpha) / a0;
    }
    for (int i = 0; i < PERCH_SPECTRUM_BANDS; i++) {
        double f = 45 * pow(260, (double)i / (PERCH_SPECTRUM_BANDS - 1));          // 45 Hz to 11.7 kHz
        double w = 2 * M_PI * fmin(f, m->rate * 0.45) / m->rate;
        double alpha = sin(w) / (2 * 5.0), a0 = 1 + alpha;
        m->fb[i] = (float)(alpha / a0);
        m->f1[i] = (float)(-2 * cos(w) / a0);
        m->f2[i] = (float)((1 - alpha) / a0);
        m->tilt[i] = (float)pow(f / 200, 0.35);            // music gets quieter towards the treble
    }
    // Kick drums live below 80 Hz. A voice has next to nothing there.
    double w = 2 * M_PI * 75 / m->rate, alpha = sin(w) / (2 * 0.7071), a0 = 1 + alpha;
    m->lb0 = (1 - cos(w)) / 2 / a0;
    m->la1 = -2 * cos(w) / a0;
    m->la2 = (1 - alpha) / a0;
    m->step = (int)(m->rate * 0.0025);
    m->sinceHit = 10;
    return m;
}

void perch_meter_destroy(PerchMeter *m) {
    if (!m) return;
    perch_meter_stop(m);
    free(m);
}

float perch_meter_level(PerchMeter *m, int32_t band) {
    if (band < 0 || band >= PERCH_METER_BANDS) return 0;
    return atomic_load_explicit(&m->level[band], memory_order_relaxed);
}
float perch_meter_spectrum(PerchMeter *m, int32_t band) {
    if (band < 0 || band >= PERCH_SPECTRUM_BANDS) return 0;
    return atomic_load_explicit(&m->fine[band], memory_order_relaxed);
}
float perch_meter_peak(PerchMeter *m) { return atomic_load_explicit(&m->peak, memory_order_relaxed); }

int32_t perch_meter_hits(PerchMeter *m) { return atomic_load_explicit(&m->hits, memory_order_acquire); }
float perch_meter_hit_power(PerchMeter *m) { return atomic_load_explicit(&m->hitPower, memory_order_relaxed); }

/// One sample for the drum detector.
static void listen(PerchMeter *m, double s) {
    double y = s;
    for (int i = 0; i < 4; i += 2) {
        double x = y;
        y = m->lb0 * x + m->lz[i];
        m->lz[i] = 2 * m->lb0 * x - m->la1 * y + m->lz[i + 1];
        m->lz[i + 1] = m->lb0 * x - m->la2 * y;
    }
    double deep = fabs(y), all = fabs(s);
    if (deep > m->deep) m->deep = deep;
    if (all > m->song) m->song = all;
    if (++m->fill < m->step) return;
    m->fill = 0;

    double seconds = m->step / m->rate;
    m->sinceHit += seconds;
    double before = m->past[m->place];              // 20 ms ago
    m->past[m->place] = m->deep;
    m->place = (m->place + 1) % PERCH_PAST;
    double rise = m->deep - before;
    if (m->deep > m->deepTop) m->deepTop = m->deep;
    // Compared with the hardest drum, but never with less than a share of the whole song. That keeps voices out.
    double scale = fmax(m->deepTop, 0.22 * m->song);
    if (rise > 0.26 * scale && m->song > 0.003 && m->sinceHit > 0.2) {
        m->sinceHit = 0;
        // Sudden and deep is hard. Drums that are quiet in the mix count for less.
        double sudden = fmin(0.25 + (rise / scale - 0.26) * 2.6, 1), share = fmin(m->deepTop / (0.45 * m->song), 1);
        atomic_store_explicit(&m->hitPower, (float)(sudden * (0.4 + 0.6 * share)), memory_order_relaxed);
        atomic_fetch_add_explicit(&m->hits, 1, memory_order_release);
    }
    m->deep *= exp(-seconds / 0.035);
    m->deepTop *= exp(-seconds / 8);
    m->song *= exp(-seconds / 12);
}

static void measure(PerchMeter *m, const AudioBufferList *in) {
    if (!in || in->mNumberBuffers == 0) return;
    // A headset microphone can come first, so the tapped sound is always the last input.
    const AudioBuffer *source = &in->mBuffers[in->mNumberBuffers - 1];
    const float *x = source->mData;
    uint32_t channels = source->mNumberChannels;
    if (!x || channels == 0) return;
    uint32_t frames = source->mDataByteSize / (channels * sizeof(float));
    if (frames == 0) return;

    double loud[PERCH_METER_BANDS] = {0};
    float fine[PERCH_SPECTRUM_BANDS] = {0};
    float peak = atomic_load_explicit(&m->peak, memory_order_relaxed);
    for (uint32_t n = 0; n < frames; n++) {
        double s = channels > 1 ? (x[n * channels] + x[n * channels + 1]) * 0.5 : x[n];
        if (!isfinite(s)) s = 0;
        if (fabs(s) > peak) peak = (float)fabs(s);
        listen(m, s);
        for (int i = 0; i < PERCH_METER_BANDS; i++) {
            double y = m->b0[i] * s + m->z1[i];
            m->z1[i] = m->z2[i] - m->a1[i] * y;
            m->z2[i] = -m->b0[i] * s - m->a2[i] * y;
            double a = fabs(y);
            if (a > loud[i]) loud[i] = a;
        }
        float v = (float)s;
        for (int i = 0; i < PERCH_SPECTRUM_BANDS; i++) {
            float y = m->fb[i] * v + m->g1[i];
            m->g1[i] = m->g2[i] - m->f1[i] * y;
            m->g2[i] = -m->fb[i] * v - m->f2[i] * y;
            float z = m->fb[i] * y + m->h1[i];              // twice, so that neighbours stay apart
            m->h1[i] = m->h2[i] - m->f1[i] * z;
            m->h2[i] = -m->fb[i] * y - m->f2[i] * z;
            float a = fabsf(z);
            if (a > fine[i]) fine[i] = a;
        }
    }
    atomic_store_explicit(&m->peak, peak, memory_order_relaxed);

    double seconds = frames / m->rate;
    float drop = (float)exp(-seconds / 0.13);
    m->top *= exp(-seconds / 10);
    for (int i = 0; i < PERCH_SPECTRUM_BANDS; i++) {
        m->held[i] = fmaxf(fine[i] * m->tilt[i], m->held[i] * drop);
        if (m->held[i] > m->top) m->top = m->held[i];
    }
    for (int i = 0; i < PERCH_SPECTRUM_BANDS; i++) {
        // In decibels, as ears hear it. 34 dB below the loudest is the bottom.
        double level = 1 + 20 * log10(fmax(m->held[i], 1e-7) / fmax(m->top, 0.004)) / 34;
        atomic_store_explicit(&m->fine[i], (float)fmin(fmax(level, 0), 1), memory_order_relaxed);
    }
    double fall = exp(-seconds / 0.16), forget = exp(-seconds / 6);
    for (int i = 0; i < PERCH_METER_BANDS; i++) {
        double held = m->envelope[i] * fall;
        m->envelope[i] = loud[i] > held ? loud[i] : held;      // jumps up, falls back gently
        double top = m->loudest[i] * forget;
        m->loudest[i] = m->envelope[i] > top ? m->envelope[i] : top;
        double level = m->envelope[i] / fmax(m->loudest[i], 0.004);   // quiet hiss stays quiet
        atomic_store_explicit(&m->level[i], (float)fmin(level, 1), memory_order_relaxed);
    }
}

#ifdef __APPLE__
static OSStatus callback(AudioObjectID device, const AudioTimeStamp *now, const AudioBufferList *in,
                         const AudioTimeStamp *inTime, AudioBufferList *out, const AudioTimeStamp *outTime,
                         void *context) {
    if (out) for (uint32_t b = 0; b < out->mNumberBuffers; b++)
        if (out->mBuffers[b].mData) memset(out->mBuffers[b].mData, 0, out->mBuffers[b].mDataByteSize);
    measure(context, in);
    return noErr;
}
int32_t perch_meter_start(PerchMeter *m, uint32_t device) {
    perch_meter_stop(m);
    OSStatus status = AudioDeviceCreateIOProcID(device, callback, m, &m->proc);
    if (status != noErr) { m->proc = NULL; return status; }
    m->device = device;
    status = AudioDeviceStart(device, m->proc);
    if (status != noErr) perch_meter_stop(m);
    return status;
}
void perch_meter_stop(PerchMeter *m) {
    if (!m->proc) return;
    AudioDeviceStop(m->device, m->proc);
    AudioDeviceDestroyIOProcID(m->device, m->proc);
    m->proc = NULL;
}
#else
int32_t perch_meter_start(PerchMeter *m, uint32_t device) { (void)m; (void)device; return -1; }
void perch_meter_stop(PerchMeter *m) { (void)m; }
#endif
