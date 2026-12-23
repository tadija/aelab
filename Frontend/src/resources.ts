/** Own callbacks and timers for exactly one mounted component or connection. */
export class Resources {
  private cleanup = new Set<() => void>();
  private closed = false;
  get disposed() { return this.closed; }
  add(cleanup: () => void) {
    if (this.closed) cleanup();
    else this.cleanup.add(cleanup);
    return () => { this.cleanup.delete(cleanup); };
  }
  timeout(callback: () => void, delay: number) {
    if (this.closed) return;
    const timer = setTimeout(() => {
      forget();
      if (!this.closed) callback();
    }, delay);
    const forget = this.add(() => clearTimeout(timer));
  }
  interval(callback: () => void, delay: number) {
    if (this.closed) return;
    const timer = setInterval(() => { if (!this.closed) callback(); }, delay);
    this.add(() => clearInterval(timer));
  }
  listen(target: EventTarget, type: string, callback: EventListener, options?: AddEventListenerOptions) {
    if (this.closed) return;
    target.addEventListener(type, callback, options);
    this.add(() => target.removeEventListener(type, callback, options));
  }
  dispose() {
    if (this.closed) return;
    this.closed = true;
    // Run every cleanup even if one resource fails to release.
    const errors: unknown[] = [];
    const pending = [...this.cleanup].reverse();
    this.cleanup.clear();
    for (const cleanup of pending) {
      try { cleanup(); } catch (error) { errors.push(error); }
    }
    if (errors.length) console.error('Resource cleanup failed', errors);
  }
}
