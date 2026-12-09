import { Constants } from '../common/Constants';
import { BenchmarkResult } from '../model/BenchmarkResult';
import { nominalHz, ProfileId, SamplingProfile } from '../model/SamplingProfile';
import { SensorStatsListener } from '../sensor/FusedInclinometerController';

/** Rate of one sensor stream, computed from the sensor's own timestamps rather than wall-clock time. */
class StreamCounter {
  count: number = 0;
  firstNs: number = 0;
  lastNs: number = 0;
  intervalSumMs: number = 0;
  intervalSumSqMs: number = 0;

  reset(): void {
    this.count = 0;
    this.firstNs = 0;
    this.lastNs = 0;
    this.intervalSumMs = 0;
    this.intervalSumSqMs = 0;
  }

  add(timestampNs: number): void {
    if (!Number.isFinite(timestampNs) || timestampNs <= 0) {
      return;
    }
    if (this.count === 0) {
      this.firstNs = timestampNs;
    } else {
      const intervalMs: number = (timestampNs - this.lastNs) / Constants.NS_PER_MS;
      this.intervalSumMs += intervalMs;
      this.intervalSumSqMs += intervalMs * intervalMs;
    }
    this.lastNs = timestampNs;
    this.count++;
  }

  rateHz(): number {
    if (this.count < 2 || this.lastNs <= this.firstNs) {
      return 0;
    }
    return (this.count - 1) / ((this.lastNs - this.firstNs) / Constants.NS_PER_SECOND);
  }

  /** Standard deviation of the sample interval in milliseconds. */
  jitterMs(): number {
    const n: number = this.count - 1;
    if (n < 2) {
      return 0;
    }
    const mean: number = this.intervalSumMs / n;
    return Math.sqrt(Math.max(0, this.intervalSumSqMs / n - mean * mean));
  }
}

/** Collects delivered rates, interval jitter and angle noise for one benchmark window. */
export class StatsCollector implements SensorStatsListener {
  private accel: StreamCounter = new StreamCounter();
  private gyro: StreamCounter = new StreamCounter();
  private baro: StreamCounter = new StreamCounter();
  private pitchCount: number = 0;
  private pitchSum: number = 0;
  private pitchSumSq: number = 0;

  reset(): void {
    this.accel.reset();
    this.gyro.reset();
    this.baro.reset();
    this.pitchCount = 0;
    this.pitchSum = 0;
    this.pitchSumSq = 0;
  }

  onAccelerometer(timestampNs: number): void {
    this.accel.add(timestampNs);
  }

  onGyroscope(timestampNs: number): void {
    this.gyro.add(timestampNs);
  }

  onBarometer(timestampNs: number): void {
    this.baro.add(timestampNs);
  }

  onAngles(pitchDeg: number, rollDeg: number): void {
    if (!Number.isFinite(pitchDeg)) {
      return;
    }
    this.pitchCount++;
    this.pitchSum += pitchDeg;
    this.pitchSumSq += pitchDeg * pitchDeg;
  }

  toResult(profile: SamplingProfile, estimatedCurrentMa: number): BenchmarkResult {
    let noise: number = 0;
    if (this.pitchCount > 1) {
      const mean: number = this.pitchSum / this.pitchCount;
      noise = Math.sqrt(Math.max(0, this.pitchSumSq / this.pitchCount - mean * mean));
    }
    const profileId: ProfileId = profile.id;
    return {
      profileId: profileId,
      nominalHz: nominalHz(profile),
      accelHz: this.accel.rateHz(),
      gyroHz: this.gyro.rateHz(),
      baroHz: this.baro.rateHz(),
      jitterMs: this.accel.jitterMs(),
      pitchNoiseDeg: noise,
      estimatedCurrentMa: estimatedCurrentMa
    };
  }
}
