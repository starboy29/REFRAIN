// Five-band equaliser. Everything on the audio thread is here: no locks, no allocation.
#include "EQ.h"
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

static const double centres[PERCH_EQ_BANDS] = {60, 230, 910, 3600, 14000};

typedef struct { double b0, b1, b2, a1, a2; } Coefficients;

struct PerchEQ {
    double rate;
    _Atomic float gain[PERCH_EQ_BANDS];
    _Atomic uint32_t version;
    _Atomic float peak;
    // Below: audio thread only.
    uint32_t seen;
    Coefficients c[PERCH_EQ_BANDS];
    double z[PERCH_EQ_BANDS][2][2];
#ifdef __APPLE__
    AudioObjectID device;
    AudioDeviceIOProcID proc;
#endif
};

static void recompute(PerchEQ *eq) {
    for (int i = 0; i < PERCH_EQ_BANDS; i++) {
        double g = atomic_load_explicit(&eq->gain[i], memory_order_relaxed);
        double f = fmin(centres[i], eq->rate * 0.45);
        double A = pow(10, g / 40), w = 2 * M_PI * f / eq->rate;
        double alpha = sin(w) / (2 * 0.8), k = cos(w), a0 = 1 + alpha / A;
        eq->c[i] = (Coefficients){(1 + alpha * A) / a0, -2 * k / a0, (1 - alpha * A) / a0,
                                  -2 * k / a0, (1 - alpha / A) / a0};
    }
}

PerchEQ *perch_eq_create(double rate) {
    PerchEQ *eq = calloc(1, sizeof *eq);
    if (!eq) return NULL;
    eq->rate = rate > 0 ? rate : 48000;
    recompute(eq);
    return eq;
}

void perch_eq_destroy(PerchEQ *eq) {
    if (!eq) return;
    perch_eq_stop(eq);
    free(eq);
}

void perch_eq_set_gain(PerchEQ *eq, int32_t band, float db) {
    if (band < 0 || band >= PERCH_EQ_BANDS) return;
    atomic_store_explicit(&eq->gain[band], fmaxf(-12, fminf(12, db)), memory_order_relaxed);
    atomic_fetch_add_explicit(&eq->version, 1, memory_order_release);
}

float perch_eq_peak(PerchEQ *eq) { return atomic_load_explicit(&eq->peak, memory_order_relaxed); }

// Leaves normal levels untouched and rounds off only what would clip.
static double limit(double x) {
    double a = fabs(x);
    return a <= 0.9 ? x : copysign(0.9 + 0.1 * tanh((a - 0.9) / 0.1), x);
}

static void render(PerchEQ *eq, const AudioBufferList *in, AudioBufferList *out) {
    if (!out) return;
    for (uint32_t b = 0; b < out->mNumberBuffers; b++)
        if (out->mBuffers[b].mData) memset(out->mBuffers[b].mData, 0, out->mBuffers[b].mDataByteSize);
    if (!in || in->mNumberBuffers == 0 || out->mNumberBuffers == 0) return;

    uint32_t version = atomic_load_explicit(&eq->version, memory_order_acquire);
    if (version != eq->seen) { eq->seen = version; recompute(eq); }

    // A headset microphone can come first, so the tapped app is always the last input.
    const AudioBuffer *source = &in->mBuffers[in->mNumberBuffers - 1];
    const float *x = source->mData;
    uint32_t sc = source->mNumberChannels;
    if (!x || sc == 0) return;
    uint32_t frames = source->mDataByteSize / (sc * sizeof(float));

    // Left and right are either two channels of one buffer or two separate buffers.
    AudioBuffer *first = &out->mBuffers[0];
    if (!first->mData || first->mNumberChannels == 0) return;
    uint32_t step = first->mNumberChannels;
    float *left = first->mData, *right = NULL;
    uint32_t room = first->mDataByteSize / (step * sizeof(float));
    uint32_t rightStep = step;
    if (step >= 2) right = left + 1;
    else if (out->mNumberBuffers > 1 && out->mBuffers[1].mData && out->mBuffers[1].mNumberChannels > 0) {
        right = out->mBuffers[1].mData;
        rightStep = out->mBuffers[1].mNumberChannels;
        uint32_t other = out->mBuffers[1].mDataByteSize / (rightStep * sizeof(float));
        if (other < room) room = other;
    }
    if (frames > room) frames = room;

    float peak = atomic_load_explicit(&eq->peak, memory_order_relaxed);
    for (uint32_t n = 0; n < frames; n++) {
        double s[2] = {x[n * sc], x[n * sc + (sc > 1 ? 1 : 0)]};
        for (int ch = 0; ch < 2; ch++) {
            float a = fabsf((float)s[ch]);
            if (a > peak) peak = a;
            for (int i = 0; i < PERCH_EQ_BANDS; i++) {
                Coefficients *c = &eq->c[i];
                double *z = eq->z[i][ch], y = c->b0 * s[ch] + z[0];
                z[0] = c->b1 * s[ch] - c->a1 * y + z[1];
                z[1] = c->b2 * s[ch] - c->a2 * y;
                s[ch] = y;
            }
        }
        if (right) {
            left[n * step] = (float)limit(s[0]);
            right[n * rightStep] = (float)limit(s[1]);
        } else {
            left[n * step] = (float)limit((s[0] + s[1]) / 2);
        }
    }
    atomic_store_explicit(&eq->peak, peak, memory_order_relaxed);
}

#ifdef __APPLE__
static OSStatus callback(AudioObjectID device, const AudioTimeStamp *now, const AudioBufferList *in,
                         const AudioTimeStamp *inTime, AudioBufferList *out, const AudioTimeStamp *outTime,
                         void *context) {
    render(context, in, out);
    return noErr;
}
int32_t perch_eq_start(PerchEQ *eq, uint32_t device) {
    perch_eq_stop(eq);
    OSStatus status = AudioDeviceCreateIOProcID(device, callback, eq, &eq->proc);
    if (status != noErr) { eq->proc = NULL; return status; }
    eq->device = device;
    status = AudioDeviceStart(device, eq->proc);
    if (status != noErr) perch_eq_stop(eq);
    return status;
}
void perch_eq_stop(PerchEQ *eq) {
    if (!eq->proc) return;
    AudioDeviceStop(eq->device, eq->proc);
    AudioDeviceDestroyIOProcID(eq->device, eq->proc);
    eq->proc = NULL;
}
#else
int32_t perch_eq_start(PerchEQ *eq, uint32_t device) { (void)eq; (void)device; return -1; }
void perch_eq_stop(PerchEQ *eq) { (void)eq; }
#endif
