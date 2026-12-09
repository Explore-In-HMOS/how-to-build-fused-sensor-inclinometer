import { describe, it, expect } from '@ohos/hypium';
import { ComplementaryFilter } from '../main/ets/sensor/ComplementaryFilter';
import { Constants } from '../main/ets/common/Constants';

const G: number = Constants.STANDARD_GRAVITY;
const DEG: number = Constants.RAD_TO_DEG;

export default function localUnitTest() {
  describe('ComplementaryFilter', () => {
    it('initializesFromGravityWhenFlat', 0, () => {
      const filter: ComplementaryFilter = new ComplementaryFilter();
      expect(filter.updateAccelerometer(0, 0, G, 1_000_000, 1, true)).assertTrue();
      expect(Math.abs(filter.pitch * DEG) < 0.01).assertTrue();
      expect(Math.abs(filter.roll * DEG) < 0.01).assertTrue();
      expect(Math.abs(filter.tilt() * DEG) < 0.01).assertTrue();
    });

    it('readsThirtyDegreeRoll', 0, () => {
      const filter: ComplementaryFilter = new ComplementaryFilter();
      const angle: number = 30 / DEG;
      filter.updateAccelerometer(0, G * Math.sin(angle), G * Math.cos(angle), 1_000_000, 1, true);
      expect(Math.abs(filter.roll * DEG - 30) < 0.01).assertTrue();
    });

    it('rejectsInvalidAcceleration', 0, () => {
      const filter: ComplementaryFilter = new ComplementaryFilter();
      expect(filter.updateAccelerometer(0, 0, 0, 1_000_000, 1, true)).assertFalse();
      expect(filter.updateAccelerometer(NaN, 0, G, 1_000_000, 1, true)).assertFalse();
    });

    it('gyroscopeIntegratesWhenAccelerometerIsDistrusted', 0, () => {
      const filter: ComplementaryFilter = new ComplementaryFilter();
      filter.rebase(0, 0, G);
      // 0.5 rad/s for 1 s at 50 Hz with trust 0: pure integration, about 28.6 degrees.
      for (let i = 0; i < 50; i++) {
        filter.updateGyroscope(0.5, 0, 0.02, 0, 0, G, 0);
      }
      expect(Math.abs(filter.pitch - 0.5) < 1e-6).assertTrue();
    });

    it('accelerometerRemovesGyroscopeBias', 0, () => {
      const filter: ComplementaryFilter = new ComplementaryFilter();
      filter.rebase(0, 0, G);
      // A constant 0.01 rad/s bias with a flat watch must settle near zero, not drift.
      for (let i = 0; i < 1500; i++) {
        filter.updateGyroscope(0.01, 0.01, 0.02, 0, 0, G, 1);
      }
      expect(Math.abs(filter.pitch * DEG) < 0.5).assertTrue();
      expect(Math.abs(filter.roll * DEG) < 0.5).assertTrue();
    });

    it('sameTimeConstantAtDifferentRates', 0, () => {
      // Step from 0 to 20 degrees of roll: after 1 s both rates must reach almost the same angle.
      const target: number = 20 / DEG;
      const fast: ComplementaryFilter = new ComplementaryFilter();
      const slow: ComplementaryFilter = new ComplementaryFilter();
      fast.rebase(0, 0, G);
      slow.rebase(0, 0, G);
      for (let i = 0; i < 50; i++) {
        fast.updateGyroscope(0, 0, 0.02, 0, G * Math.sin(target), G * Math.cos(target), 1);
      }
      for (let i = 0; i < 25; i++) {
        slow.updateGyroscope(0, 0, 0.04, 0, G * Math.sin(target), G * Math.cos(target), 1);
      }
      expect(Math.abs(fast.roll - slow.roll) * DEG < 0.5).assertTrue();
    });

    it('rollWrapsAcrossHalfTurn', 0, () => {
      expect(Math.abs(ComplementaryFilter.wrap(Math.PI + 0.1) - (-Math.PI + 0.1)) < 1e-9).assertTrue();
    });
  });
}
