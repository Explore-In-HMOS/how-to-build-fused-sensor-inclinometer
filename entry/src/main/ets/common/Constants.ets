/**
 * Shared constants for sensor fusion, altitude compensation, power management and benchmarking.
 * Units are part of every name so the values can be checked against the Sensor Service Kit reference:
 * sensor timestamps and intervals are nanoseconds, accelerometer data is m/s², gyroscope data is rad/s
 * and barometer data is hPa.
 */
export class Constants {
  // ---------- Logging ----------
  static readonly LOG_DOMAIN: number = 0x0000;
  static readonly LOG_TAG: string = 'FusedInclinometer';

  // ---------- Units ----------
  static readonly NS_PER_SECOND: number = 1_000_000_000;
  static readonly NS_PER_MS: number = 1_000_000;
  static readonly RAD_TO_DEG: number = 180 / Math.PI;

  // ---------- Sensor fusion ----------
  /** Complementary filter time constant. alpha = tau / (tau + dt) keeps the response identical at any rate. */
  static readonly FUSION_TIME_CONSTANT_S: number = 0.5;
  /** Low-pass time constant used when the gyroscope is switched off (Eco profile). */
  static readonly ACCEL_ONLY_TIME_CONSTANT_S: number = 0.3;
  /** A gap longer than this is treated as a pause: the filter rebases on gravity instead of integrating it. */
  static readonly MAX_SAMPLE_GAP_S: number = 0.5;
  /** Acceleration magnitudes below this (m/s²) are rejected as invalid (free fall or bad sample). */
  static readonly MIN_VALID_ACCEL_SQ: number = 0.01;

  // ---------- Altitude compensation ----------
  /** ISA standard sea-level pressure in hPa, passed to sensor.getDeviceAltitude(). */
  static readonly SEA_LEVEL_PRESSURE_HPA: number = 1013.25;
  static readonly MIN_VALID_PRESSURE_HPA: number = 300;
  static readonly MAX_VALID_PRESSURE_HPA: number = 1100;
  static readonly PRESSURE_TIME_CONSTANT_S: number = 1.0;
  static readonly VERTICAL_SPEED_TIME_CONSTANT_S: number = 2.0;
  /** Standard gravity (m/s²) at sea level. */
  static readonly STANDARD_GRAVITY: number = 9.80665;
  /** Mean Earth radius (m) used by the free-air gravity model g(h) = g0 * (R / (R + h))². */
  static readonly EARTH_RADIUS_M: number = 6_371_000;
  static readonly MIN_ALTITUDE_M: number = -500;
  static readonly MAX_ALTITUDE_M: number = 9000;
  /** |a| may differ from the expected gravity by up to this (m/s²) before accelerometer trust reaches zero. */
  static readonly ACCEL_TOLERANCE_MS2: number = 1.5;
  /** Above this climb or descent rate (m/s) the wrist is moving vertically (stairs, lift). */
  static readonly VERTICAL_SPEED_LIMIT_MS: number = 0.5;
  /** Accelerometer trust multiplier while vertical motion is detected. */
  static readonly VERTICAL_MOTION_TRUST: number = 0.5;

  // ---------- Power ----------
  /** At or below this battery level, while not charging, the controller switches to the Eco profile. */
  static readonly LOW_BATTERY_PERCENT: number = 20;
  static readonly BATTERY_CHECK_INTERVAL_MS: number = 60_000;

  // ---------- Benchmark ----------
  static readonly BENCHMARK_WARMUP_MS: number = 1500;
  static readonly BENCHMARK_WINDOW_MS: number = 10_000;
  static readonly FILTER_COST_ITERATIONS: number = 20_000;

  // ---------- UI ----------
  /** Angle (degrees) at which the bubble reaches the edge of the level. */
  static readonly LEVEL_FULL_SCALE_DEG: number = 30;
  static readonly LEVEL_TRAVEL_VP: number = 40;
}
