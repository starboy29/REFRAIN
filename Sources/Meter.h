#ifndef PERCH_METER_H
#define PERCH_METER_H
#include <stdint.h>

#define PERCH_METER_BANDS 12
#define PERCH_SPECTRUM_BANDS 42

typedef struct PerchMeter PerchMeter;

/// Measures how loud each part of the sound is, from deep bass to high treble. Keeps no audio.
PerchMeter *perch_meter_create(double sampleRate);
void perch_meter_destroy(PerchMeter *meter);
/// 0 to 1, compared with the loudest recent moment.
float perch_meter_level(PerchMeter *meter, int32_t band);
/// A finer picture of the sound for the equalizer, 0 to 1. All bands share one scale, so quiet parts really look quiet.
float perch_meter_spectrum(PerchMeter *meter, int32_t band);
/// Drum hits so far. Only deep, sudden sounds that are loud compared with the whole song count, so a voice doesn't.
int32_t perch_meter_hits(PerchMeter *meter);
/// How hard the last hit was, from 0 to 1.
float perch_meter_hit_power(PerchMeter *meter);
/// Loudest sample so far. Zero means no sound has ever arrived.
float perch_meter_peak(PerchMeter *meter);
int32_t perch_meter_start(PerchMeter *meter, uint32_t device);
void perch_meter_stop(PerchMeter *meter);

#endif
