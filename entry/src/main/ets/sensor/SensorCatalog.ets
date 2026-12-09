import { sensor } from '@kit.SensorServiceKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Constants } from '../common/Constants';

/**
 * Snapshot of the sensors on this watch, read once with sensor.getSensorListSync().
 * It answers three questions before anything is subscribed:
 * which sensors exist, which sampling periods the hardware supports, and how much current each draws
 * (Sensor.power, in mA).
 */
export class SensorCatalog {
  private sensors: Map<number, sensor.Sensor> = new Map<number, sensor.Sensor>();

  static load(): SensorCatalog {
    const catalog: SensorCatalog = new SensorCatalog();
    try {
      const list: Array<sensor.Sensor> = sensor.getSensorListSync();
      for (const item of list) {
        if (!catalog.sensors.has(item.sensorId)) {
          catalog.sensors.set(item.sensorId, item);
        }
      }
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(Constants.LOG_DOMAIN, Constants.LOG_TAG, 'getSensorListSync failed: %{public}d', err.code);
    }
    return catalog;
  }

  has(sensorId: sensor.SensorId): boolean {
    return this.sensors.has(sensorId);
  }

  /** Estimated current in mA reported by the sensor driver, 0 when unknown. */
  powerMa(sensorId: sensor.SensorId): number {
    const item: sensor.Sensor | undefined = this.sensors.get(sensorId);
    return item !== undefined && Number.isFinite(item.power) && item.power > 0 ? item.power : 0;
  }

  logSummary(): void {
    this.sensors.forEach((item: sensor.Sensor) => {
      if (item.sensorId === sensor.SensorId.ACCELEROMETER || item.sensorId === sensor.SensorId.GYROSCOPE ||
        item.sensorId === sensor.SensorId.BAROMETER) {
        hilog.info(Constants.LOG_DOMAIN, Constants.LOG_TAG,
          'sensor=%{public}s vendor=%{public}s minPeriod=%{public}s maxPeriod=%{public}s power=%{public}s mA',
          item.sensorName, item.vendorName, String(item.minSamplePeriod), String(item.maxSamplePeriod),
          String(item.power));
      }
    });
  }
}
