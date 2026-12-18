#ifndef PERCH_EQ_H
#define PERCH_EQ_H
#include <stdint.h>

#define PERCH_EQ_BANDS 5

typedef struct PerchEQ PerchEQ;

PerchEQ *perch_eq_create(double sampleRate);
void perch_eq_destroy(PerchEQ *eq);
void perch_eq_set_gain(PerchEQ *eq, int32_t band, float decibels);
/// Loudest sample heard so far. Zero means no sound has ever arrived.
float perch_eq_peak(PerchEQ *eq);
/// Attach to and detach from an audio device. Returns 0 on success.
int32_t perch_eq_start(PerchEQ *eq, uint32_t device);
void perch_eq_stop(PerchEQ *eq);

#endif
