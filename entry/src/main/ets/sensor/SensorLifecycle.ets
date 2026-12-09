/** Anything that holds sensor subscriptions and must release them when the app leaves the foreground. */
export interface Pausable {
  pause(): void;
  resume(): void;
}

/**
 * Connects the visible page's sensor owner to UIAbility onForeground/onBackground,
 * so no sensor keeps running while the watch shows another app or the screen is off.
 */
export class SensorLifecycle {
  private static current: Pausable | undefined = undefined;
  private static suspended: Pausable | undefined = undefined;

  /** A pushed destination takes the sensors over; the previous owner is paused until handBack(). */
  static takeOver(owner: Pausable): void {
    const previous: Pausable | undefined = SensorLifecycle.current;
    if (previous !== undefined && previous !== owner) {
      SensorLifecycle.suspended = previous;
      previous.pause();
    }
    SensorLifecycle.current = owner;
  }

  /** Called when the destination is destroyed (popped); the suspended owner resumes. */
  static handBack(owner: Pausable): void {
    if (SensorLifecycle.current === owner) {
      SensorLifecycle.current = undefined;
    }
    const previous: Pausable | undefined = SensorLifecycle.suspended;
    SensorLifecycle.suspended = undefined;
    if (previous !== undefined) {
      SensorLifecycle.current = previous;
      previous.resume();
    }
  }

  static isSuspended(owner: Pausable): boolean {
    return SensorLifecycle.suspended === owner;
  }

  static attach(owner: Pausable): void {
    SensorLifecycle.current = owner;
  }

  static detach(owner: Pausable): void {
    if (SensorLifecycle.current === owner) {
      SensorLifecycle.current = undefined;
    }
  }

  static background(): void {
    SensorLifecycle.current?.pause();
  }

  static foreground(): void {
    SensorLifecycle.current?.resume();
  }
}
