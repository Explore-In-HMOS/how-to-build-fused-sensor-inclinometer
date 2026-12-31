> **Note:** To access all shared projects, get information about environment setup, and view other guides, please visit [Explore-In-HMOS Index](https://github.com/Explore-In-HMOS/hmos-index).
>
> **Catalog:** See this project with related samples on the [catalog website](https://explore-in-hmos.github.io/projects/how-to-build-fused-sensor-inclinometer/), or [browse all samples](https://explore-in-hmos.github.io/). New here? Read the [introduction article](https://medium.com/huawei-developers/600-open-source-samples-for-building-harmonyos-apps-24bbb370caf6).

# How To Build Fused Sensor Inclinometer

A real-time inclinometer for HarmonyOS smart wearables. The app fuses accelerometer and gyroscope data with a complementary filter to measure pitch, roll and total tilt. It uses the barometer to compensate for altitude and vertical motion. The codelab also covers sampling profiles for smooth feedback, battery-aware sensor usage, and an on-watch benchmark that compares performance across watch models.

# Preview

<div>
  <img src="screenshots/1.png" width="25%">
  <img src="screenshots/2.png" width="25%">
  <img src="screenshots/3.png" width="25%">

</div>

# Use Cases

- **Accelerometer + Gyroscope Fusion**: Combines the gyroscope's smooth short-term response with the accelerometer's absolute gravity reference. The filter weight is derived from the sample interval (`alpha = tau / (tau + dt)`, `tau = 0.5 s`), so the filter behaves the same at every sampling rate.
- **Sampling Rate Profiles**: Switch between Precision, Balanced and Eco from the watch screen. Each profile sets the sensor interval, the barometer interval and the UI refresh limit.
- **Barometer Altitude Compensation**: Converts smoothed pressure to altitude with `sensor.getDeviceAltitude`, computes the expected gravity at that altitude, and lowers the accelerometer weight when `|a|` differs from it or when vertical motion (stairs, lifts) is detected. Shows relative altitude and vertical speed; tap the altitude row to re-zero it.
- **Battery Aware Measurement**: Turns off the gyroscope in Eco, switches to Eco automatically at ≤ 20 % battery while not charging, shows the estimated sensor current from `Sensor.power`, and releases every subscription when the page is hidden or the app goes to the background.
- **Performance Benchmarks**: Runs every profile for 10 s on the same pipeline and reports delivered sensor rates, sample interval jitter, angle noise, estimated current and the CPU cost of one filter update. Results are also written to HiLog as `BENCH,` CSV lines so results from different watch models can be compared.

**Sampling Profiles**

| Profile | Accel / Gyro interval | Gyroscope | Barometer interval | UI refresh | When to use |
|---|---|---|---|---|---|
| Precision | 20 ms (`'game'`, 50 Hz) | On | 200 ms | ~30 Hz | Short, precise measurements |
| Balanced (default) | 40 ms (25 Hz) | On | 200 ms | ~15 Hz | Continuous use; 25 Hz is well above the ~5 Hz bandwidth of wrist tilt |
| Eco | 200 ms (`'normal'`, 5 Hz) | Off | 1000 ms | 5 Hz | Low battery or long sessions |

**Target APIs**

| Module | Method / Field | Role |
|---|---|---|
| Sensor Service Kit | `sensor.getSensorListSync` | Checks sensor availability and reads `power` (mA) and sample period ranges |
| Sensor Service Kit | `sensor.on` / `sensor.off` | Subscribes to `ACCELEROMETER`, `GYROSCOPE` and `BAROMETER` with a per-profile `interval` (ns) |
| Sensor Service Kit | `sensor.getDeviceAltitude` | Converts sea-level and current pressure (hPa) to altitude (m) |
| AccelerometerResponse / GyroscopeResponse | `x` / `y` / `z` / `timestamp` | Gravity vector (m/s²), angular velocity (rad/s) and nanosecond timestamps |
| BarometerResponse | `pressure` | Atmospheric pressure in hPa |
| Basic Services Kit | `batteryInfo.batterySOC` / `chargingStatus` | Battery level and charging state for the Eco rule |
| Basic Services Kit | `deviceInfo.marketName` / `productModel` | Labels benchmark results by watch model |
| UIAbility / ArkUI lifecycle | `onForeground` / `onBackground` / `onPageShow` / `onPageHide` | Starts sensors only while visible and releases them otherwise |

# Tech Stack

- **Languages**: ArkTS, ArkUI
- **Frameworks**: HarmonyOS SDK 6.0.1(21)
- **Tools**: DevEco Studio
- **Libraries**:
  - `@kit.SensorServiceKit` — Accelerometer, gyroscope and barometer subscriptions, sensor list and altitude conversion
  - `@kit.BasicServicesKit` — Battery information, device information and error types
  - `@kit.ArkUI` — Wearable interface, level indicator, navigation and page lifecycle
  - `@kit.AbilityKit` — UIAbility lifecycle and application entry point
  - `@kit.PerformanceAnalysisKit` — HiLog diagnostics and benchmark CSV output

# Directory Structure

```
entry/src/main/
├── ets/
│   ├── benchmark/
│   │   ├── BenchmarkRunner.ets             // Runs each profile, filter cost test, BENCH log output
│   │   └── StatsCollector.ets              // Delivered rate, jitter and angle noise statistics
│   ├── common/
│   │   └── Constants.ets                   // Fusion, altitude, power and benchmark constants
│   ├── entryability/
│   │   └── EntryAbility.ets                // UIAbility, foreground/background sensor handling
│   ├── model/
│   │   ├── BenchmarkResult.ets             // Benchmark state, result and report models
│   │   ├── InclinometerReading.ets         // Reading and measurement status model
│   │   └── SamplingProfile.ets             // Precision / Balanced / Eco sampling profiles
│   ├── pages/
│   │   ├── BenchmarkPage.ets               // Benchmark start, progress and results
│   │   └── InclinometerPage.ets            // Level, angles, altitude, profile and power info
│   └── sensor/
│       ├── AltitudeCompensator.ets         // Pressure → altitude, g(h), vertical motion, accel trust
│       ├── ComplementaryFilter.ets         // Rate-independent accelerometer + gyroscope fusion
│       ├── FusedInclinometerController.ets // Subscriptions, fusion pipeline, auto Eco, UI throttling
│       ├── PowerAdvisor.ets                // Battery snapshot, Eco rule, sensor current estimate
│       ├── SensorCatalog.ets               // Sensor availability and Sensor.power lookup
│       └── SensorLifecycle.ets             // Releases sensors when the app leaves the foreground
└── resources/base/
    ├── element/
    │   ├── color.json                      // UI colors
    │   └── string.json                     // Labels, values and status texts
    └── profile/
        └── main_pages.json                 // InclinometerPage and BenchmarkPage registration
```

# Constraints and Restrictions

## Requirements

1) Configure signing in **File → Project Structure → Signing Configs**.
2) Change `bundleName` in `AppScope/app.json5` to your own bundle name.
3) Use a physical watch. The Previewer and emulator cannot provide accelerometer, gyroscope or barometer data.
4) Keep the watch still on a flat surface while the benchmark runs; noise values are only meaningful at rest.
5) Altitude uses the standard sea-level pressure (1013.25 hPa). The absolute value changes with the weather, so the app shows altitude relative to the start (or the last re-zero).
6) Measurement runs only while a page is visible. Background measurement is not supported.

## Supported Devices

- Huawei Watch 5

## Permissions

- `ohos.permission.ACCELEROMETER` — Reads acceleration, including the gravity component.
- `ohos.permission.GYROSCOPE` — Reads angular velocity around the device axes.
- The barometer, `batteryInfo` and `deviceInfo` need no permission.

# License

**How To Build Fused Sensor Inclinometer** is distributed under the terms of the MIT License.
See the [LICENSE](./LICENSE) for more information.
