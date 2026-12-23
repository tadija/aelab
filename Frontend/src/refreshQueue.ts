/** Automatic polls coalesce; a manual refresh always runs after an existing poll. */
export class RefreshQueue {
  private generation = 0;
  invalidate() { this.generation++; this.pending.clear(); }
  private pending = new Map<string, Promise<void>>();
  async run(id: string, automatic: boolean, work: () => Promise<void>): Promise<void> {
    const generation = this.generation;
    const previous = this.pending.get(id);
    if (previous) {
      if (automatic) return previous;
      await previous.catch(() => {});
      if (generation !== this.generation) return;
      return this.run(id, false, work);
    }
    // Defer work until the map owns it, including synchronously throwing work.
    const next = Promise.resolve().then(() => {
      if (generation !== this.generation) return;
      return work();
    });
    this.pending.set(id, next);
    try { await next; }
    finally { if (this.pending.get(id) === next) this.pending.delete(id); }
  }
}
