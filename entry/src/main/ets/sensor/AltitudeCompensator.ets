import { sensor } from '@kit.SensorServiceKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Constants } from '../common/Constants';

/**
 * Turns barometer pressure into altitude and uses it to decide how far the accelerometer can be trusted.
 *
 * 1. Altitude: smoothed pressure goes to sensor.getDeviceAltitude(seaPressure, currentPressure).
 * 2. Expected gravity: g(h) = g0 * (R / (R + h))². Gravity drops by about 0.003 m/s² per km, so mountain
 *    readings are not penalised as "linear acceleration".
 * 3. Vertical motion: a climb or descent faster than VERTICAL_SPEED_LIMIT_MS (stairs, lifts) adds vertical
 *    acceleration that the accelerometer reads as tilt, so its weight is reduced.
 *
 * Without a barometer, standard gravity is used and vertical motion is not detected.
 */
export class AltitudeCompensator {
  available: boolean = false;
  pressureHpa: number = 0;
  altitudeM: number = 0;
  verticalSpeedMs: number = 0;
  private referenceAltitudeM: number = 0;
  private hasReference: boolean = false;
  private lastPressureTimestampNs: number = 0;
  private lastAltitudeTimestampNs: number = 0;
  private requestPending: boolean = false;
  private generation: number = 0;

  reset(): void {
    ++this.generation;
    this.available = false;
    this.pressureHpa = 0;
    this.altitudeM = 0;
    this.verticalSpeedMs = 0;
    this.referenceAltitudeM = 0;
    this.hasReference = false;
    this.lastPressureTimestampNs = 0;
    this.lastAltitudeTimestampNs = 0;
    this.requestPending = false;
  }

  /** Sets the current altitude as the zero point for relativeAltitude(). */
  rezero(): void {
    if (this.available) {
      this.referenceAltitudeM = this.altitudeM;
      this.hasReference = true;
    }
  }

  relativeAltitude(): number {
    return this.hasReference ? this.altitudeM - this.referenceAltitudeM : 0;
  }

  onPressure(pressureHpa: number, timestampNs: number): void {
    if (!Number.isFinite(pressureHpa) || pressureHpa < Constants.MIN_VALID_PRESSURE_HPA ||
      pressureHpa > Constants.MAX_VALID_PRESSURE_HPA) {
      return;
    }
    const dt: number = (timestampNs - this.lastPressureTimestampNs) / Constants.NS_PER_SECOND;
    if (this.pressureHpa === 0 || this.lastPressureTimestampNs === 0 || dt <= 0 || dt > 10) {
      this.pressureHpa = pressureHpa;
    } else {
      this.pressureHpa += (pressureHpa - this.pressureHpa) * (dt / (Constants.PRESSURE_TIME_CONSTANT_S + dt));
    }
    this.lastPressureTimestampNs = timestampNs;
    this.requestAltitude(this.pressureHpa, timestampNs);
  }

  /** Gravity expected at the current altitude, in m/s². */
  expectedGravity(): number {
    if (!this.available) {
      return Constants.STANDARD_GRAVITY;
    }
    const h: number = Math.max(Constants.MIN_ALTITUDE_M, Math.min(Constants.MAX_ALTITUDE_M, this.altitudeM));
    const ratio: number = Constants.EARTH_RADIUS_M / (Constants.EARTH_RADIUS_M + h);
    return Constants.STANDARD_GRAVITY * ratio * ratio;
  }

  /** Accelerometer weight between 0 and 1 for the complementary filter. */
  accelerometerTrust(ax: number, ay: number, az: number): number {
    const magnitude: number = Math.sqrt(ax * ax + ay * ay + az * az);
    const error: number = Math.abs(magnitude - this.expectedGravity());
    let trust: number = Math.max(0, Math.min(1, 1 - error / Constants.ACCEL_TOLERANCE_MS2));
    if (this.available && Math.abs(this.verticalSpeedMs) > Constants.VERTICAL_SPEED_LIMIT_MS) {
      trust *= Constants.VERTICAL_MOTION_TRUST;
    }
    return trust;
  }

  private requestAltitude(pressureHpa: number, timestampNs: number): void {
    if (this.requestPending) {
      // A request is still running; the next pressure sample will catch up.
      return;
    }
    this.requestPending = true;
    const session: number = this.generation;
    try {
      sensor.getDeviceAltitude(Constants.SEA_LEVEL_PRESSURE_HPA, pressureHpa)
        .then((altitude: number) => {
          if (session === this.generation) {
            this.requestPending = false;
            this.applyAltitude(altitude, timestampNs);
          }
        })
        .catch((err: BusinessError) => {
          if (session === this.generation) {
            this.requestPending = false;
            hilog.warn(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'getDeviceAltitude failed: %{public}d', err.code);
            this.applyAltitude(AltitudeCompensator.barometricAltitude(pressureHpa), timestampNs);
          }
        });
    } catch (error) {
      this.requestPending = false;
      const err: BusinessError = error as BusinessError;
      hilog.warn(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'getDeviceAltitude threw: %{public}d', err.code);
      this.applyAltitude(AltitudeCompensator.barometricAltitude(pressureHpa), timestampNs);
    }
  }

  /** International barometric formula. Used only if getDeviceAltitude() is unavailable. */
  private static barometricAltitude(pressureHpa: number): number {
    return 44330 * (1 - Math.pow(pressureHpa / Constants.SEA_LEVEL_PRESSURE_HPA, 1 / 5.255));
  }

  private applyAltitude(altitudeM: number, timestampNs: number): void {
    if (!Number.isFinite(altitudeM)) {
      return;
    }
    if (!this.available) {
      this.available = true;
      this.altitudeM = altitudeM;
      this.referenceAltitudeM = altitudeM;
      this.hasReference = true;
      this.lastAltitudeTimestampNs = timestampNs;
      return;
    }
    const dt: number = (timestampNs - this.lastAltitudeTimestampNs) / Constants.NS_PER_SECOND;
    if (dt > 0 && dt < 10) {
      const rawSpeed: number = (altitudeM - this.altitudeM) / dt;
      const k: number = dt / (Constants.VERTICAL_SPEED_TIME_CONSTANT_S + dt);
      this.verticalSpeedMs += (rawSpeed - this.verticalSpeedMs) * k;
    }
    this.altitudeM = altitudeM;
    this.lastAltitudeTimestampNs = timestampNs;
  }
}
