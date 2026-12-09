import { Constants } from '../common/Constants';

/**
 * Complementary filter that fuses accelerometer and gyroscope data into pitch and roll (radians).
 *
 * - The gyroscope is smooth and responsive but drifts when integrated.
 * - The accelerometer gives an absolute gravity reference but is noisy and disturbed by wrist motion.
 *
 * angle = predicted + k * (accelAngle - predicted), with predicted = angle + rate * dt
 * k = (1 - alpha) * trust, alpha = tau / (tau + dt)
 *
 * Deriving alpha from dt keeps the filter's time constant at FUSION_TIME_CONSTANT_S whatever sampling
 * profile is active, so changing the rate changes smoothness and power, not the filter's behaviour.
 * `trust` (0..1) comes from AltitudeCompensator and lowers the accelerometer weight during linear motion.
 */
export class ComplementaryFilter {
  pitch: number = 0;
  roll: number = 0;
  initialized: boolean = false;
  private lastAccelTimestampNs: number = 0;

  static pitchFromGravity(ax: number, ay: number, az: number): number {
    return Math.atan2(-ax, Math.sqrt(ay * ay + az * az));
  }

  static rollFromGravity(ay: number, az: number): number {
    return Math.atan2(ay, az);
  }

  /** Wraps an angle to (-PI, PI] so roll never jumps when it crosses ±180°. */
  static wrap(angle: number): number {
    return Math.atan2(Math.sin(angle), Math.cos(angle));
  }

  static isValidAcceleration(ax: number, ay: number, az: number): boolean {
    return Number.isFinite(ax) && Number.isFinite(ay) && Number.isFinite(az) &&
      ax * ax + ay * ay + az * az >= Constants.MIN_VALID_ACCEL_SQ;
  }

  reset(): void {
    this.pitch = 0;
    this.roll = 0;
    this.initialized = false;
    this.lastAccelTimestampNs = 0;
  }

  /** Initializes directly from gravity. Used on the first sample and after a long pause. */
  rebase(ax: number, ay: number, az: number): void {
    this.pitch = ComplementaryFilter.pitchFromGravity(ax, ay, az);
    this.roll = ComplementaryFilter.rollFromGravity(ay, az);
    this.initialized = true;
  }

  /**
   * Handles an accelerometer sample.
   * With the gyroscope running, the sample is only stored by the caller and fused on the next gyroscope
   * callback, so gravity is not counted twice. Without the gyroscope (Eco), the accelerometer is low-passed.
   */
  updateAccelerometer(ax: number, ay: number, az: number, timestampNs: number, trust: number,
    gyroscopeActive: boolean): boolean {
    if (!ComplementaryFilter.isValidAcceleration(ax, ay, az)) {
      return false;
    }
    const previousNs: number = this.lastAccelTimestampNs;
    this.lastAccelTimestampNs = timestampNs;
    if (!this.initialized) {
      this.rebase(ax, ay, az);
      return true;
    }
    if (gyroscopeActive) {
      return true;
    }
    const dt: number = (timestampNs - previousNs) / Constants.NS_PER_SECOND;
    if (previousNs === 0 || !Number.isFinite(dt) || dt <= 0 || dt > Constants.MAX_SAMPLE_GAP_S * 4) {
      // Eco runs at 5 Hz, so its gap limit is wider than the gyroscope's.
      this.rebase(ax, ay, az);
      return true;
    }
    const k: number = dt / (Constants.ACCEL_ONLY_TIME_CONSTANT_S + dt) * trust;
    const pitchAcc: number = ComplementaryFilter.pitchFromGravity(ax, ay, az);
    const rollAcc: number = ComplementaryFilter.rollFromGravity(ay, az);
    this.pitch = ComplementaryFilter.wrap(this.pitch + k * ComplementaryFilter.wrap(pitchAcc - this.pitch));
    this.roll = ComplementaryFilter.wrap(this.roll + k * ComplementaryFilter.wrap(rollAcc - this.roll));
    return true;
  }

  /**
   * Integrates the gyroscope and corrects drift with the latest gravity vector.
   * @param pitchRate angular velocity about the pitch axis (rad/s)
   * @param rollRate angular velocity about the roll axis (rad/s)
   * @param dt elapsed time between gyroscope samples (s)
   */
  updateGyroscope(pitchRate: number, rollRate: number, dt: number,
    ax: number, ay: number, az: number, trust: number): boolean {
    if (!this.initialized || !Number.isFinite(dt) || dt <= 0 || dt > Constants.MAX_SAMPLE_GAP_S ||
      !Number.isFinite(pitchRate) || !Number.isFinite(rollRate)) {
      return false;
    }
    const alpha: number = Constants.FUSION_TIME_CONSTANT_S / (Constants.FUSION_TIME_CONSTANT_S + dt);
    const k: number = (1 - alpha) * Math.max(0, Math.min(1, trust));
    const predictedPitch: number = this.pitch + pitchRate * dt;
    const predictedRoll: number = this.roll + rollRate * dt;
    const pitchAcc: number = ComplementaryFilter.pitchFromGravity(ax, ay, az);
    const rollAcc: number = ComplementaryFilter.rollFromGravity(ay, az);
    this.pitch = ComplementaryFilter.wrap(predictedPitch + k * ComplementaryFilter.wrap(pitchAcc - predictedPitch));
    this.roll = ComplementaryFilter.wrap(predictedRoll + k * ComplementaryFilter.wrap(rollAcc - predictedRoll));
    return true;
  }

  /** Angle between the watch face normal and vertical, in radians. */
  tilt(): number {
    const c: number = Math.cos(this.pitch) * Math.cos(this.roll);
    return Math.acos(Math.max(-1, Math.min(1, c)));
  }
}
