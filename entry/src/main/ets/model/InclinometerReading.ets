import { ProfileId } from './SamplingProfile';

export enum MeasurementStatus {
  MEASURING = 'measuring',
  SENSOR_UNAVAILABLE = 'sensor_unavailable',
  ERROR = 'error',
  STOPPED = 'stopped'
}

export interface InclinometerReading {
  /** Rotation about the device Y axis, in degrees. */
  pitch: number;
  /** Rotation about the device X axis, in degrees. */
  roll: number;
  /** Total angle between the watch face and the horizontal plane, in degrees. */
  tilt: number;
  /** False when the watch has no barometer or no pressure sample has arrived yet. */
  altitudeAvailable: boolean;
  /** Altitude change since the measurement started or was re-zeroed, in metres. */
  relativeAltitude: number;
  /** Smoothed climb (+) or descent (-) rate, in m/s. */
  verticalSpeed: number;
  /** 0..1 weight currently given to the accelerometer correction. */
  accelTrust: number;
  /** Profile actually running (may be Eco while the requested profile is different). */
  profileId: ProfileId;
  /** True when low battery forced the Eco profile. */
  autoEco: boolean;
  /** False when the gyroscope is off (Eco profile or missing hardware). */
  gyroscopeActive: boolean;
  status: MeasurementStatus;
}
