import { Constants } from '../common/Constants';
import { InclinometerReading, MeasurementStatus } from '../model/InclinometerReading';
import { nextProfileId, nominalHz, getProfile, ProfileId } from '../model/SamplingProfile';
import { FusedInclinometerController } from '../sensor/FusedInclinometerController';
import { BatterySnapshot, PowerAdvisor } from '../sensor/PowerAdvisor';
import { SensorLifecycle } from '../sensor/SensorLifecycle';
import { BenchmarkPage } from './BenchmarkPage';

const BENCHMARK_DESTINATION: string = 'BenchmarkPage';

@Entry
@Component
struct InclinometerPage {
  @State private pitch: number = 0;
  @State private roll: number = 0;
  @State private tilt: number = 0;
  @State private altitudeAvailable: boolean = false;
  @State private relativeAltitude: number = 0;
  @State private verticalSpeed: number = 0;
  @State private accelTrust: number = 1;
  @State private profileId: ProfileId = ProfileId.BALANCED;
  @State private requestedProfileId: ProfileId = ProfileId.BALANCED;
  @State private autoEco: boolean = false;
  @State private status: MeasurementStatus = MeasurementStatus.STOPPED;
  @State private batteryPercent: number = -1;
  @State private estimatedCurrentMa: number = 0;
  private controller: FusedInclinometerController = new FusedInclinometerController(
    (reading: InclinometerReading) => this.applyReading(reading));
  private pathStack: NavPathStack = new NavPathStack();

  onPageShow(): void {
    if (SensorLifecycle.isSuspended(this.controller)) {
      // BenchmarkPage is open and owns the sensors; it hands them back when it is popped.
      return;
    }
    SensorLifecycle.attach(this.controller);
    this.controller.start();
    this.refreshPower();
  }

  onPageHide(): void {
    SensorLifecycle.detach(this.controller);
    this.controller.stop();
  }

  aboutToDisappear(): void {
    SensorLifecycle.detach(this.controller);
    this.controller.stop();
  }

  private applyReading(reading: InclinometerReading): void {
    this.pitch = reading.pitch;
    this.roll = reading.roll;
    this.tilt = reading.tilt;
    this.altitudeAvailable = reading.altitudeAvailable;
    this.relativeAltitude = reading.relativeAltitude;
    this.verticalSpeed = reading.verticalSpeed;
    this.accelTrust = reading.accelTrust;
    this.status = reading.status;
    if (reading.profileId !== this.profileId || reading.autoEco !== this.autoEco) {
      this.profileId = reading.profileId;
      this.autoEco = reading.autoEco;
      this.refreshPower();
    }
  }

  private refreshPower(): void {
    const battery: BatterySnapshot = PowerAdvisor.snapshot();
    this.batteryPercent = battery.percent;
    this.estimatedCurrentMa =
      PowerAdvisor.estimatedCurrentMa(this.controller.getProfile(), this.controller.getCatalog());
  }

  private cycleProfile(): void {
    this.requestedProfileId = nextProfileId(this.requestedProfileId);
    this.controller.setProfile(this.requestedProfileId);
    this.refreshPower();
  }

  private openBenchmark(): void {
    this.pathStack.pushPathByName(BENCHMARK_DESTINATION, null);
  }

  @Builder
  destinationBuilder(name: string) {
    if (name === BENCHMARK_DESTINATION) {
      BenchmarkPage()
    }
  }

  /** Maps an angle to the bubble offset, saturating at LEVEL_FULL_SCALE_DEG. */
  private bubbleOffset(angleDeg: number): number {
    const normalized: number = Math.max(-1, Math.min(1, angleDeg / Constants.LEVEL_FULL_SCALE_DEG));
    return normalized * Constants.LEVEL_TRAVEL_VP;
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

  private statusResource(): Resource {
    switch (this.status) {
      case MeasurementStatus.MEASURING:
        return this.autoEco ? $r('app.string.status_low_battery_eco') : $r('app.string.status_measuring');
      case MeasurementStatus.SENSOR_UNAVAILABLE:
        return $r('app.string.status_sensor_unavailable');
      case MeasurementStatus.ERROR:
        return $r('app.string.status_error');
      default:
        return $r('app.string.status_stopped');
    }
  }

  private bubbleColor(): Resource {
    if (this.tilt < 1) {
      return $r('app.color.level_ok');
    }
    return this.accelTrust < 0.5 ? $r('app.color.status_warning') : $r('app.color.level_accent');
  }

  private formatSigned(value: number, digits: number): string {
    const text: string = value.toFixed(digits);
    return value >= 0 ? `+${text}` : text;
  }

  build() {
    Navigation(this.pathStack) {
      Scroll() {
        Column({ space: 4 }) {
          Text($r('app.string.EntryAbility_label'))
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_secondary'))
            .margin({ top: 28 })

          Stack() {
            Circle().width(116).height(116).fill($r('app.color.level_surface'))
              .stroke($r('app.color.level_border')).strokeWidth(2)
            Circle().width(40).height(40).fillOpacity(0)
              .stroke($r('app.color.level_grid')).strokeWidth(1)
            Rect().width(1).height(100).fill($r('app.color.level_grid'))
            Rect().width(100).height(1).fill($r('app.color.level_grid'))
            Circle().width(18).height(18).fill(this.bubbleColor())
              .shadow({ radius: 8, color: this.bubbleColor() })
              // X runs across the screen and Y along it: pitch moves the bubble sideways, roll moves it up/down.
              .translate({ x: this.bubbleOffset(this.pitch), y: this.bubbleOffset(this.roll) })
              .animation({ duration: 60, curve: Curve.Linear })
          }
          .width(120)
          .height(120)

          Text($r('app.string.tilt_value', this.tilt.toFixed(1)))
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))

          Row({ space: 10 }) {
            Text($r('app.string.pitch_value', this.formatSigned(this.pitch, 1)))
              .fontSize(13).fontColor($r('app.color.text_primary'))
            Text($r('app.string.roll_value', this.formatSigned(this.roll, 1)))
              .fontSize(13).fontColor($r('app.color.text_primary'))
          }

          if (this.altitudeAvailable) {
            Text($r('app.string.altitude_value', this.formatSigned(this.relativeAltitude, 1),
              this.formatSigned(this.verticalSpeed, 2)))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .onClick(() => this.controller.rezeroAltitude())
          } else {
            Text($r('app.string.altitude_unavailable'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }

          Text(this.statusResource())
            .fontSize(11)
            .fontColor(this.status === MeasurementStatus.MEASURING && !this.autoEco ?
              $r('app.color.level_accent') : $r('app.color.status_warning'))

          Button() {
            Row({ space: 4 }) {
              Text(this.profileLabel(this.profileId))
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
              Text($r('app.string.hz_suffix', nominalHz(getProfile(this.profileId)).toFixed(0)))
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
            }
          }
          .type(ButtonType.Capsule)
          .height(34)
          .padding({ left: 14, right: 14 })
          .backgroundColor($r('app.color.button_background'))
          .margin({ top: 4 })
          .onClick(() => this.cycleProfile())

          Text($r('app.string.power_value',
            this.batteryPercent >= 0 ? `${this.batteryPercent.toFixed(0)}%` : '--',
            this.estimatedCurrentMa > 0 ? this.estimatedCurrentMa.toFixed(2) : '--'))
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))

          Button() {
            Text($r('app.string.benchmark_open'))
              .fontSize(13)
              .fontColor($r('app.color.text_primary'))
          }
          .type(ButtonType.Capsule)
          .height(34)
          .padding({ left: 14, right: 14 })
          .backgroundColor($r('app.color.button_secondary'))
          .margin({ top: 4, bottom: 36 })
          .onClick(() => this.openBenchmark())
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
    }
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .hideToolBar(true)
    .navDestination(this.destinationBuilder)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
