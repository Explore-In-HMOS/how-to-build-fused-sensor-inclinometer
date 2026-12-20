# How To Build Fused Sensor Inclinometer

HarmonyOS smart watch codelab: a real-time inclinometer that fuses accelerometer and gyroscope data with a rate-independent complementary filter (`alpha = tau / (tau + dt)`) to show pitch, roll and total tilt on a level indicator. The barometer feeds `sensor.getDeviceAltitude` for relative altitude and vertical speed and lowers the accelerometer weight during vertical motion or when `|a|` differs from expected gravity. Three sampling profiles (Precision, Balanced, Eco) set sensor intervals and UI refresh; Eco turns the gyroscope off and is chosen automatically at low battery when not charging. A benchmark screen runs every profile for 10 s and reports delivered rate, jitter, angle noise, estimated current and filter CPU cost, also logged to HiLog as `BENCH,` CSV lines. Part of the [Explore-In-HMOS sample catalog](https://github.com/Explore-In-HMOS/hmos-index).

## Project

| | |
|---|---|
| Platform | Smart wearable (HarmonyOS watch), `deviceTypes: ["wearable"]` |
| Language | ArkTS with ArkUI, Stage model, one `@Entry` page with `Navigation`; the benchmark is a `NavDestination` |
| SDK | HarmonyOS 6.0.1(21), target and compatible (`build-profile.json5`); `modelVersion` 6.1.1 |
| Kits | Sensor Service Kit (`sensor.on`/`off` for `ACCELEROMETER`, `GYROSCOPE`, `BAROMETER`, `getSensorListSync`, `getDeviceAltitude`), Basic Services Kit (`batteryInfo`, `deviceInfo`), Performance Analysis Kit (`hilog`), Ability Kit, ArkUI |
| Permissions | `ohos.permission.ACCELEROMETER`, `ohos.permission.GYROSCOPE` |
| Bundle | `com.hmosdemos.wearable.how_to_build_fused_sensor_inclinometer` |
| Tested on | Huawei Watch 5 |

## Layout

| Path | Role |
|---|---|
| `entry/src/main/ets/pages/InclinometerPage.ets` | Level, angles, altitude (tap to re-zero), profile switch, power info; hosts `Navigation` |
| `entry/src/main/ets/pages/BenchmarkPage.ets` | Benchmark start, progress and results (`NavDestination`) |
| `entry/src/main/ets/sensor/FusedInclinometerController.ets` | Subscriptions per profile, fusion pipeline, auto Eco, UI throttling |
| `entry/src/main/ets/sensor/ComplementaryFilter.ets` | Accelerometer + gyroscope fusion |
| `entry/src/main/ets/sensor/AltitudeCompensator.ets` | Pressure smoothing, altitude, g(h), vertical motion, accelerometer trust; barometric formula fallback |
| `entry/src/main/ets/sensor/PowerAdvisor.ets`, `SensorCatalog.ets` | Battery snapshot, Eco rule, current estimate from `Sensor.power`, sensor availability |
| `entry/src/main/ets/sensor/SensorLifecycle.ets` | Single owner of the sensors; pauses on background, hands over to the benchmark and back |
| `entry/src/main/ets/benchmark/` | `BenchmarkRunner` (profiles, filter cost, `BENCH` log) and `StatsCollector` |
| `entry/src/main/ets/model/SamplingProfile.ets` | Profile table: motion and barometer intervals (ns), gyroscope on/off, UI refresh |
| `entry/src/main/ets/common/Constants.ets` | Fusion, altitude, power and benchmark constants |

## How the sensors are owned

- Only one `Pausable` owns the sensors at a time. `EntryAbility.onForeground`/`onBackground` call `SensorLifecycle.foreground()`/`background()`; pages `attach`/`detach` in `onPageShow`/`onPageHide`, and the benchmark uses `takeOver`/`handBack`. New sensor users must go through this class.
- Every `sensor.on` has a matching `sensor.off` with the same callback reference; keep the callbacks as fields.
- Intervals are in nanoseconds; the hardware clamps them to its supported range.

## Before it runs

- Use a physical watch: the Previewer and emulator give no accelerometer, gyroscope or barometer data.
- Keep the watch still on a flat surface during the benchmark; noise figures are only meaningful at rest.
- Altitude is relative to the start or last re-zero (standard 1013.25 hPa sea-level pressure).

## Build and run

1. Open the repository root in DevEco Studio 6.0.1 or later; the first sync runs `ohpm install`.
2. Signing: `signingConfigs` in `build-profile.json5` is empty on purpose. Use File > Project Structure > Signing Configs > Automatically generate signature, or a manual profile with the watch UDID.
3. Build: Build > Build Hap(s), or `hvigorw assembleHap --mode module -p product=default` with the DevEco command line tools.
4. Run on a watch. Device setup: [Run on a Smart Wearable](https://github.com/Explore-In-HMOS/hmos-index/blob/main/docs/GETTING_STARTED.md#5-run-on-a-smart-wearable).

## Conventions

- Write "HarmonyOS", never "HarmonyOS NEXT" or "Harmony OS", in code, strings and docs.
- The first line of `README.md` is the catalog index note; keep it first. README titles use "How To ..." with every word capitalized.
- Never commit signing material (`*.p12`, `*.cer`, `*.p7b`).
- License: MIT, `Copyright (c) <year> Explore-In-HMOS`.
