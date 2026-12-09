import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Constants } from '../common/Constants';
import { BenchmarkReport, BenchmarkResult, BenchmarkState } from '../model/BenchmarkResult';
import { InclinometerReading, MeasurementStatus } from '../model/InclinometerReading';
import { profileKey, SAMPLING_PROFILES, SamplingProfile } from '../model/SamplingProfile';
import { ComplementaryFilter } from '../sensor/ComplementaryFilter';
import { FusedInclinometerController } from '../sensor/FusedInclinometerController';
import { PowerAdvisor } from '../sensor/PowerAdvisor';
import { Pausable } from '../sensor/SensorLifecycle';
import { StatsCollector } from './StatsCollector';

export type BenchmarkListener = (state: BenchmarkState, step: number, report: BenchmarkReport) => void;

/**
 * Runs every sampling profile for BENCHMARK_WINDOW_MS on the same pipeline as the live page and records:
 * delivered sensor rates, accelerometer interval jitter, fused pitch noise (watch lying still),
 * estimated sensor current and the CPU cost of one filter update.
 *
 * Every result is also written to HiLog as a CSV line starting with "BENCH," so results from different
 * watch models can be collected with: hdc hilog | grep BENCH
 */
export class BenchmarkRunner implements Pausable {
  private collector: StatsCollector = new StatsCollector();
  private controller: FusedInclinometerController;
  private listener: BenchmarkListener;
  private timer: number = -1;
  private running: boolean = false;
  private report: BenchmarkReport;

  constructor(listener: BenchmarkListener) {
    this.listener = listener;
    // Auto Eco is disabled so every profile is measured as requested.
    this.controller = new FusedInclinometerController((reading: InclinometerReading) => this.onReading(reading),
      SAMPLING_PROFILES[0].id, false);
    this.report = BenchmarkRunner.emptyReport();
  }

  isRunning(): boolean {
    return this.running;
  }

  start(): void {
    if (this.running) {
      return;
    }
    this.running = true;
    this.report = BenchmarkRunner.emptyReport();
    this.report.filterCostUs = BenchmarkRunner.measureFilterCostUs();
    hilog.info(Constants.LOG_DOMAIN, Constants.LOG_TAG,
      'BENCH,device,profile,nominalHz,accelHz,gyroHz,baroHz,jitterMs,pitchNoiseDeg,estCurrentMa,filterCostUs');
    this.runStep(0);
  }

  /** Stops early, for example when the page is hidden or the app goes to the background. */
  abort(): void {
    if (!this.running) {
      return;
    }
    this.finish(BenchmarkState.INTERRUPTED);
  }

  pause(): void {
    this.abort();
  }

  resume(): void {
    // A benchmark window cannot be resumed meaningfully; the user starts a new run.
  }

  private runStep(index: number): void {
    if (!this.running) {
      return;
    }
    if (index >= SAMPLING_PROFILES.length) {
      this.finish(BenchmarkState.DONE);
      return;
    }
    const profile: SamplingProfile = SAMPLING_PROFILES[index];
    this.listener(BenchmarkState.RUNNING, index, this.report);
    this.controller.setStatsListener(undefined);
    this.controller.stop();
    this.controller.setProfile(profile.id);
    this.controller.start();
    if (!this.running) {
      return; // start() reported an unavailable sensor or an error.
    }
    // Warm-up: skip the first samples while the sensor hub settles on the new rate.
    this.timer = setTimeout(() => {
      this.collector.reset();
      this.controller.setStatsListener(this.collector);
      this.timer = setTimeout(() => {
        this.controller.setStatsListener(undefined);
        const result: BenchmarkResult = this.collector.toResult(profile,
          PowerAdvisor.estimatedCurrentMa(profile, this.controller.getCatalog()));
        this.report.results.push(result);
        this.log(result);
        this.runStep(index + 1);
      }, Constants.BENCHMARK_WINDOW_MS);
    }, Constants.BENCHMARK_WARMUP_MS);
  }

  private onReading(reading: InclinometerReading): void {
    if (this.running && (reading.status === MeasurementStatus.SENSOR_UNAVAILABLE ||
      reading.status === MeasurementStatus.ERROR)) {
      this.finish(BenchmarkState.UNAVAILABLE);
    }
  }

  private finish(state: BenchmarkState): void {
    this.running = false;
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
    this.controller.setStatsListener(undefined);
    this.controller.stop();
    this.listener(state, SAMPLING_PROFILES.length, this.report);
  }

  private log(result: BenchmarkResult): void {
    hilog.info(Constants.LOG_DOMAIN, Constants.LOG_TAG,
      'BENCH,%{public}s,%{public}s,%{public}s,%{public}s,%{public}s,%{public}s,%{public}s,%{public}s,%{public}s,%{public}s',
      this.report.productModel, profileKey(result.profileId), result.nominalHz.toFixed(1),
      result.accelHz.toFixed(1), result.gyroHz.toFixed(1), result.baroHz.toFixed(1), result.jitterMs.toFixed(2),
      result.pitchNoiseDeg.toFixed(3), result.estimatedCurrentMa.toFixed(2), this.report.filterCostUs.toFixed(2));
  }

  private static emptyReport(): BenchmarkReport {
    let deviceName: string = '';
    let productModel: string = '';
    try {
      deviceName = deviceInfo.marketName;
      productModel = deviceInfo.productModel;
    } catch (_) {
      // Device information is informational only.
    }
    return {
      deviceName: deviceName,
      productModel: productModel,
      filterCostUs: 0,
      results: []
    };
  }

  /** Average time of one fusion step on synthetic data, in microseconds. */
  private static measureFilterCostUs(): number {
    const filter: ComplementaryFilter = new ComplementaryFilter();
    filter.rebase(0, 0, Constants.STANDARD_GRAVITY);
    const iterations: number = Constants.FILTER_COST_ITERATIONS;
    const startMs: number = Date.now();
    for (let i = 0; i < iterations; i++) {
      const wobble: number = Math.sin(i * 0.01);
      filter.updateGyroscope(wobble * 0.1, -wobble * 0.1, 0.02, wobble, -wobble, Constants.STANDARD_GRAVITY, 1);
    }
    const elapsedMs: number = Date.now() - startMs;
    return elapsedMs * 1000 / iterations;
  }
}
