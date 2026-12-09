import { ProfileId } from './SamplingProfile';

export enum BenchmarkState {
  IDLE = 'idle',
  RUNNING = 'running',
  DONE = 'done',
  INTERRUPTED = 'interrupted',
  UNAVAILABLE = 'unavailable'
}

export interface BenchmarkResult {
  profileId: ProfileId;
  /** Requested motion sensor rate. */
  nominalHz: number;
  /** Delivered rates, measured from sensor timestamps. 0 when the stream was off. */
  accelHz: number;
  gyroHz: number;
  baroHz: number;
  /** Standard deviation of the accelerometer sample interval, in milliseconds. */
  jitterMs: number;
  /** Standard deviation of the fused pitch angle while the watch is still, in degrees. */
  pitchNoiseDeg: number;
  /** Sum of Sensor.power (mA) for the sensors this profile keeps on. */
  estimatedCurrentMa: number;
}

export interface BenchmarkReport {
  deviceName: string;
  productModel: string;
  /** Average cost of one complementary filter update, in microseconds. */
  filterCostUs: number;
  results: BenchmarkResult[];
}
