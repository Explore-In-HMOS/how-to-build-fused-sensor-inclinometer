/**
 * Sampling profiles trade update smoothness for battery life.
 *
 * Human wrist tilt rarely contains motion above ~5 Hz, so by Nyquist anything from 10 Hz up is enough to
 * follow it; higher rates mainly reduce gyroscope integration error and visual latency.
 * The intervals map to SensorFrequency modes from the Sensor Service Kit reference:
 *   'game'   = 20,000,000 ns  (50 Hz)
 *   'ui'     = 60,000,000 ns  (~16.7 Hz)
 *   'normal' = 200,000,000 ns (5 Hz, also the default when no interval is given)
 * The hardware clamps any requested interval to its supported range.
 */
export enum ProfileId {
  PRECISION = 0,
  BALANCED = 1,
  ECO = 2
}

export interface SamplingProfile {
  id: ProfileId;
  /** Accelerometer and gyroscope reporting interval in nanoseconds. */
  motionIntervalNs: number;
  /** Eco switches the gyroscope off completely and relies on a low-passed accelerometer. */
  useGyroscope: boolean;
  /** Pressure changes slowly, so the barometer always runs far below the motion rate. */
  barometerIntervalNs: number;
  /** ArkUI state is refreshed at most this often; sensors may still report faster. */
  uiIntervalMs: number;
}

export const SAMPLING_PROFILES: SamplingProfile[] = [
  {
    id: ProfileId.PRECISION,
    motionIntervalNs: 20_000_000, // 'game', 50 Hz
    useGyroscope: true,
    barometerIntervalNs: 200_000_000,
    uiIntervalMs: 33
  },
  {
    id: ProfileId.BALANCED,
    motionIntervalNs: 40_000_000, // 25 Hz, recommended default
    useGyroscope: true,
    barometerIntervalNs: 200_000_000,
    uiIntervalMs: 66
  },
  {
    id: ProfileId.ECO,
    motionIntervalNs: 200_000_000, // 'normal', 5 Hz
    useGyroscope: false,
    barometerIntervalNs: 1_000_000_000,
    uiIntervalMs: 200
  }
];

export function getProfile(id: ProfileId): SamplingProfile {
  for (const profile of SAMPLING_PROFILES) {
    if (profile.id === id) {
      return profile;
    }
  }
  return SAMPLING_PROFILES[1];
}

export function nextProfileId(id: ProfileId): ProfileId {
  switch (id) {
    case ProfileId.PRECISION:
      return ProfileId.BALANCED;
    case ProfileId.BALANCED:
      return ProfileId.ECO;
    default:
      return ProfileId.PRECISION;
  }
}

export function nominalHz(profile: SamplingProfile): number {
  return 1_000_000_000 / profile.motionIntervalNs;
}

export function profileKey(id: ProfileId): string {
  switch (id) {
    case ProfileId.PRECISION:
      return 'precision';
    case ProfileId.ECO:
      return 'eco';
    default:
      return 'balanced';
  }
}
