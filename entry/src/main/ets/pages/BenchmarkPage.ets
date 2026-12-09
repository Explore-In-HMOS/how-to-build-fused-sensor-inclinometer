import { BenchmarkRunner } from '../benchmark/BenchmarkRunner';
import { BenchmarkReport, BenchmarkResult, BenchmarkState } from '../model/BenchmarkResult';
import { ProfileId, SAMPLING_PROFILES } from '../model/SamplingProfile';
import { SensorLifecycle } from '../sensor/SensorLifecycle';

/**
 * Navigation destination pushed from InclinometerPage through NavPathStack.
 * It takes the sensors over from the live inclinometer while visible (the benchmark must measure each
 * profile alone) and hands them back when it is popped.
 */
@Component
export struct BenchmarkPage {
  @State private state: BenchmarkState = BenchmarkState.IDLE;
  @State private step: number = 0;
  @State private deviceName: string = '';
  @State private filterCostUs: number = 0;
  @State private results: BenchmarkResult[] = [];
  private runner: BenchmarkRunner = new BenchmarkRunner(
    (state: BenchmarkState, step: number, report: BenchmarkReport) => this.onUpdate(state, step, report));

  private handleShown(): void {
    SensorLifecycle.takeOver(this.runner);
  }

  /** Also called when the app goes to the background; the run is aborted but the sensors stay released. */
  private handleHidden(): void {
    this.runner.abort();
  }

  /** Destroyed means popped: give the sensors back to the live inclinometer. */
  aboutToDisappear(): void {
    this.runner.abort();
    SensorLifecycle.handBack(this.runner);
  }

  private onUpdate(state: BenchmarkState, step: number, report: BenchmarkReport): void {
    this.state = state;
    this.step = step;
    this.deviceName = report.deviceName.length > 0 ? report.deviceName : report.productModel;
    this.filterCostUs = report.filterCostUs;
    this.results = report.results.slice();
  }

  private profileLabel(id: ProfileId): Resource {
    switch (id) {
      case ProfileId.PRECISION:
        return $r('app.string.profile_precision');
      case ProfileId.ECO:
        return $r('app.string.profile_eco');
      default:
        return $r('app.string.profile_balanced');
    }
  }

  private stateText(): Resource {
    switch (this.state) {
      case BenchmarkState.RUNNING:
        return $r('app.string.benchmark_running', (this.step + 1).toString(), SAMPLING_PROFILES.length.toString());
      case BenchmarkState.DONE:
        return $r('app.string.benchmark_done');
      case BenchmarkState.INTERRUPTED:
        return $r('app.string.benchmark_interrupted');
      case BenchmarkState.UNAVAILABLE:
        return $r('app.string.status_sensor_unavailable');
      default:
        return $r('app.string.benchmark_hint');
    }
  }

  private formatRate(value: number): string {
    return value > 0 ? value.toFixed(1) : '--';
  }

  @Builder
  resultCard(result: BenchmarkResult) {
    Column({ space: 2 }) {
      Row({ space: 4 }) {
        Text(this.profileLabel(result.profileId))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.level_accent'))
        Text($r('app.string.hz_suffix', result.nominalHz.toFixed(0)))
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
      }
      Text($r('app.string.benchmark_rates_row', this.formatRate(result.accelHz), this.formatRate(result.gyroHz)))
        .fontSize(11).fontColor($r('app.color.text_primary'))
      Text($r('app.string.benchmark_baro_row', this.formatRate(result.baroHz), result.jitterMs.toFixed(2)))
        .fontSize(11).fontColor($r('app.color.text_primary'))
      Text($r('app.string.benchmark_noise_row', result.pitchNoiseDeg.toFixed(3),
        result.estimatedCurrentMa > 0 ? result.estimatedCurrentMa.toFixed(2) : '--'))
        .fontSize(11).fontColor($r('app.color.text_secondary'))
    }
    .width(176)
    .padding(8)
    .borderRadius(14)
    .backgroundColor($r('app.color.level_surface'))
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 6 }) {
          Text($r('app.string.benchmark_open'))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .margin({ top: 30 })

          if (this.deviceName.length > 0) {
            Text(this.deviceName)
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }

          Text(this.stateText())
            .fontSize(11)
            .textAlign(TextAlign.Center)
            .width(170)
            .fontColor(this.state === BenchmarkState.RUNNING ?
              $r('app.color.status_warning') : $r('app.color.text_secondary'))

          if (this.state === BenchmarkState.RUNNING) {
            Progress({ value: this.step, total: SAMPLING_PROFILES.length, type: ProgressType.Linear })
              .width(140)
              .color($r('app.color.level_accent'))
          } else {
            Button() {
              Text(this.results.length > 0 ? $r('app.string.benchmark_again') : $r('app.string.benchmark_start'))
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
            }
            .type(ButtonType.Capsule)
            .height(34)
            .padding({ left: 16, right: 16 })
            .backgroundColor($r('app.color.button_background'))
            .onClick(() => this.runner.start())
          }

          if (this.filterCostUs > 0) {
            Text($r('app.string.benchmark_filter_cost', this.filterCostUs.toFixed(2)))
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }

          ForEach(this.results, (result: BenchmarkResult) => {
            this.resultCard(result)
          }, (result: BenchmarkResult) => result.profileId.toString())
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.page_background'))
    .onShown(() => this.handleShown())
    .onHidden(() => this.handleHidden())
  }
}
