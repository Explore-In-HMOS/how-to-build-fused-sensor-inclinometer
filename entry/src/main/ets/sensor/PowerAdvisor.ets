import { sensor } from '@kit.SensorServiceKit';
import { batteryInfo } from '@kit.BasicServicesKit';
import { Constants } from '../common/Constants';
import { SamplingProfile } from '../model/SamplingProfile';
import { SensorCatalog } from './SensorCatalog';

export interface BatterySnapshot {
  /** Battery state of charge in percent, -1 when unreadable. */
  percent: number;
  charging: boolean;
}

/**
 * Battery rules for continuous sensor use:
 * - read batteryInfo.batterySOC and chargingStatus (no permission needed);
 * - force the Eco profile (gyroscope off, 5 Hz) at or below LOW_BATTERY_PERCENT while not charging;
 * - estimate the sensor current of a profile from Sensor.power so the cost of each profile is visible.
 */
export class PowerAdvisor {
  static snapshot(): BatterySnapshot {
    try {
      const state: batteryInfo.BatteryChargeState = batteryInfo.chargingStatus;
      return {
        percent: batteryInfo.batterySOC,
        charging: state === batteryInfo.BatteryChargeState.ENABLE || state === batteryInfo.BatteryChargeState.FULL
      };
    } catch (_) {
      return { percent: -1, charging: false };
    }
  }

  static shouldForceEco(battery: BatterySnapshot): boolean {
    return battery.percent >= 0 && battery.percent <= Constants.LOW_BATTERY_PERCENT && !battery.charging;
  }

  /**
   * Sensor current while the profile runs, from the driver's Sensor.power values.
   * The real draw also depends on the sampling rate, CPU wake-ups and the display, so use the benchmark
   * page for comparisons between profiles.
   */
  static estimatedCurrentMa(profile: SamplingProfile, catalog: SensorCatalog): number {
    let total: number = catalog.powerMa(sensor.SensorId.ACCELEROMETER);
    if (profile.useGyroscope) {
      total += catalog.powerMa(sensor.SensorId.GYROSCOPE);
    }
    total += catalog.powerMa(sensor.SensorId.BAROMETER);
    return total;
  }
}
