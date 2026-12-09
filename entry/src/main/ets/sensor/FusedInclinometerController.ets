import { sensor } from '@kit.SensorServiceKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Constants } from '../common/Constants';
import { InclinometerReading, MeasurementStatus } from '../model/InclinometerReading';
import { getProfile, ProfileId, SamplingProfile } from '../model/SamplingProfile';
import { AltitudeCompensator } from './AltitudeCompensator';
import { ComplementaryFilter } from './ComplementaryFilter';
import { PowerAdvisor } from './PowerAdvisor';
import { SensorCatalog } from './SensorCatalog';
import { Pausable } from './SensorLifecycle';

/** Optional hooks used by the benchmark to count samples without changing the measurement path. */
export interface SensorStatsListener {
  onAccelerometer(timestampNs: number): void;
  onGyroscope(timestampNs: number): void;
  onBarometer(timestampNs: number): void;
  onAngles(pitchDeg: number, rollDeg: number): void;
}

/**
 * Owns the accelerometer, gyroscope and barometer subscriptions and feeds them into the fusion pipeline:
 *
 *   accelerometer ──► AltitudeCompensator.trust ──┐
 *   gyroscope ─────────────────────────────────────┼─► ComplementaryFilter ──► throttled UI reading
 *   barometer ──► AltitudeCompensator (altitude, g(h), vertical speed)
 */
export class FusedInclinometerController implements Pausable {
  private catalog: SensorCatalog = SensorCatalog.load();
  private filter: ComplementaryFilter = new ComplementaryFilter();
  private altitude: AltitudeCompensator = new AltitudeCompensator();
  private requestedProfileId: ProfileId;
  private profile: SamplingProfile;
  private allowAutoEco: boolean;
  private autoEco: boolean = false;
  private active: boolean = false;
  private generation: number = 0;
  private accelSubscribed: boolean = false;
  private gyroSubscribed: boolean = false;
  private baroSubscribed: boolean = false;
  private hasAcceleration: boolean = false;
  private ax: number = 0;
  private ay: number = 0;
  private az: number = 0;
  private trust: number = 1;
  private previousGyroTimestampNs: number = 0;
  private lastUiTime: number = 0;
  private batteryTimer: number = -1;
  private statsListener: SensorStatsListener | undefined = undefined;
  private onReading: (reading: InclinometerReading) => void;

  constructor(onReading: (reading: InclinometerReading) => void, profileId: ProfileId = ProfileId.BALANCED,
    allowAutoEco: boolean = true) {
    this.onReading = onReading;
    this.requestedProfileId = profileId;
    this.profile = getProfile(profileId);
    this.allowAutoEco = allowAutoEco;
    this.catalog.logSummary();
  }

  getCatalog(): SensorCatalog {
    return this.catalog;
  }

  getProfile(): SamplingProfile {
    return this.profile;
  }

  setStatsListener(listener: SensorStatsListener | undefined): void {
    this.statsListener = listener;
  }

  /** Switches profile. Sensors are re-subscribed with the new intervals if a measurement is running. */
  setProfile(profileId: ProfileId): void {
    this.requestedProfileId = profileId;
    if (this.active) {
      this.release();
      this.start();
    } else {
      this.profile = getProfile(profileId);
    }
  }

  rezeroAltitude(): void {
    this.altitude.rezero();
    this.emit(this.active ? MeasurementStatus.MEASURING : MeasurementStatus.STOPPED);
  }

  pause(): void {
    this.stop();
  }

  resume(): void {
    this.start();
  }

  start(): void {
    if (this.active) {
      return;
    }
    if (!this.catalog.has(sensor.SensorId.ACCELEROMETER)) {
      this.emit(MeasurementStatus.SENSOR_UNAVAILABLE);
      return;
    }
    this.active = true;
    ++this.generation;
    this.resetState();

    this.autoEco = this.allowAutoEco && this.requestedProfileId !== ProfileId.ECO &&
    PowerAdvisor.shouldForceEco(PowerAdvisor.snapshot());
    this.profile = getProfile(this.autoEco ? ProfileId.ECO : this.requestedProfileId);
    const useGyro: boolean = this.profile.useGyroscope && this.catalog.has(sensor.SensorId.GYROSCOPE);

    try {
      // Options.interval is in nanoseconds; the hardware clamps it to its supported range.
      this.accelSubscribed = true;
      sensor.on(sensor.SensorId.ACCELEROMETER, this.accelerometerCallback,
        { interval: this.profile.motionIntervalNs });
      if (useGyro) {
        this.gyroSubscribed = true;
        sensor.on(sensor.SensorId.GYROSCOPE, this.gyroscopeCallback, { interval: this.profile.motionIntervalNs });
      }
      if (this.catalog.has(sensor.SensorId.BAROMETER)) {
        this.baroSubscribed = true;
        sensor.on(sensor.SensorId.BAROMETER, this.barometerCallback,
          { interval: this.profile.barometerIntervalNs });
      }
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'sensor.on failed: %{public}d %{public}s',
        err.code, err.message);
      this.release();
      this.emit(MeasurementStatus.ERROR);
      return;
    }

    if (this.allowAutoEco) {
      this.batteryTimer = setInterval(() => this.checkBattery(), Constants.BATTERY_CHECK_INTERVAL_MS);
    }
    this.emit(MeasurementStatus.MEASURING);
  }

  stop(): void {
    const wasActive: boolean = this.active;
    this.release();
    if (wasActive) {
      this.emit(MeasurementStatus.STOPPED);
    }
  }

  private resetState(): void {
    this.filter.reset();
    this.altitude.reset();
    this.hasAcceleration = false;
    this.trust = 1;
    this.previousGyroTimestampNs = 0;
    this.lastUiTime = 0;
  }

  /** Unsubscribes every sensor. Each off() call is isolated so one failure cannot leak the others. */
  private release(): void {
    ++this.generation;
    this.active = false;
    if (this.batteryTimer !== -1) {
      clearInterval(this.batteryTimer);
      this.batteryTimer = -1;
    }
    if (this.gyroSubscribed) {
      this.gyroSubscribed = false;
      try {
        sensor.off(sensor.SensorId.GYROSCOPE, this.gyroscopeCallback);
      } catch (_) {
        // Continue releasing the remaining sensors.
      }
    }
    if (this.accelSubscribed) {
      this.accelSubscribed = false;
      try {
        sensor.off(sensor.SensorId.ACCELEROMETER, this.accelerometerCallback);
      } catch (_) {
        // Continue releasing the remaining sensors.
      }
    }
    if (this.baroSubscribed) {
      this.baroSubscribed = false;
      try {
        sensor.off(sensor.SensorId.BAROMETER, this.barometerCallback);
      } catch (_) {
        // Late callbacks are ignored because active is false.
      }
    }
    this.resetState();
  }

  /** Enters Eco when the battery runs low and leaves it again once the watch is charging. */
  private checkBattery(): void {
    if (!this.active) {
      return;
    }
    const forceEco: boolean = this.requestedProfileId !== ProfileId.ECO &&
    PowerAdvisor.shouldForceEco(PowerAdvisor.snapshot());
    if (forceEco !== this.autoEco) {
      hilog.info(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'Battery rule changed, autoEco=%{public}s',
        String(forceEco));
      this.release();
      this.start();
    }
  }

  private accelerometerCallback = (data: sensor.AccelerometerResponse): void => {
    if (!this.active) {
      return;
    }
    this.statsListener?.onAccelerometer(data.timestamp);
    const trust: number = this.altitude.accelerometerTrust(data.x, data.y, data.z);
    if (!this.filter.updateAccelerometer(data.x, data.y, data.z, data.timestamp, trust, this.gyroSubscribed)) {
      return;
    }
    this.ax = data.x;
    this.ay = data.y;
    this.az = data.z;
    this.trust = trust;
    this.hasAcceleration = true;
    if (!this.gyroSubscribed) {
      this.afterFusion();
    }
  };

  private gyroscopeCallback = (data: sensor.GyroscopeResponse): void => {
    if (!this.active) {
      return;
    }
    this.statsListener?.onGyroscope(data.timestamp);
    if (!this.hasAcceleration || !Number.isFinite(data.timestamp)) {
      return;
    }
    const previous: number = this.previousGyroTimestampNs;
    this.previousGyroTimestampNs = data.timestamp;
    if (previous === 0) {
      return;
    }
    const dt: number = (data.timestamp - previous) / Constants.NS_PER_SECOND;
    if (dt <= 0 || dt > Constants.MAX_SAMPLE_GAP_S) {
      // Never integrate across a pause; rebase on gravity instead.
      this.filter.rebase(this.ax, this.ay, this.az);
      return;
    }
    // Pitch is rotation about +Y, roll is rotation about +X (see ComplementaryFilter angle formulas).
    if (this.filter.updateGyroscope(data.y, data.x, dt, this.ax, this.ay, this.az, this.trust)) {
      this.afterFusion();
    }
  };

  private barometerCallback = (data: sensor.BarometerResponse): void => {
    if (!this.active) {
      return;
    }
    this.statsListener?.onBarometer(data.timestamp);
    this.altitude.onPressure(data.pressure, data.timestamp);
  };

  private afterFusion(): void {
    this.statsListener?.onAngles(this.filter.pitch * Constants.RAD_TO_DEG, this.filter.roll * Constants.RAD_TO_DEG);
    const now: number = Date.now();
    if (now - this.lastUiTime < this.profile.uiIntervalMs) {
      return;
    }
    this.lastUiTime = now;
    this.emit(MeasurementStatus.MEASURING);
  }

  private emit(status: MeasurementStatus): void {
    this.onReading({
      pitch: this.filter.pitch * Constants.RAD_TO_DEG,
      roll: this.filter.roll * Constants.RAD_TO_DEG,
      tilt: this.filter.tilt() * Constants.RAD_TO_DEG,
      altitudeAvailable: this.altitude.available,
      relativeAltitude: this.altitude.relativeAltitude(),
      verticalSpeed: this.altitude.verticalSpeedMs,
      accelTrust: this.trust,
      profileId: this.profile.id,
      autoEco: this.autoEco,
      gyroscopeActive: this.gyroSubscribed,
      status: status
    });
  }
}
