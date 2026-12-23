import { identifyConfig, configurationPayload, type Config, type Snapshot } from './model';

type Request = <T>(path: string, method?: string, body?: unknown) => Promise<T>;
export class RequestError extends Error {
  constructor(message: string, readonly status: number) { super(message); }
}

/** Keep reads and writes ordered; only small explicit mutations may retry a stale revision. */
export class ConfigurationClient {
  private current?: Snapshot;
  private generation = 0;
  reset() { this.generation++; this.current = undefined; }
  private pending = Promise.resolve();
  constructor(private request: Request, private changed: (snapshot: Snapshot) => void) {}
  private ordered<T>(operation: (generation: number) => Promise<T>): Promise<T> {
    const generation = this.generation;
    const next = this.pending.then(() => {
      if (generation !== this.generation) throw new DOMException('Configuration request cancelled', 'AbortError');
      return operation(generation);
    });
    this.pending = next.then(() => {}, () => {});
    return next;
  }
  private accept(snapshot: Snapshot, generation: number): Snapshot {
    if (generation !== this.generation) throw new DOMException('Configuration request cancelled', 'AbortError');
    snapshot = { ...snapshot, config: identifyConfig(snapshot.config) };
    this.current = snapshot; this.changed(snapshot); return snapshot;
  }
  load(): Promise<Snapshot> {
    return this.ordered(async generation => this.accept(await this.request<Snapshot>('/api/config'), generation));
  }
  replace(config: Config, revision: string): Promise<Snapshot> {
    return this.ordered(async generation => this.accept(await this.request<Snapshot>('/api/config', 'PUT', { config: configurationPayload(config), revision }), generation));
  }
  update(edit: (config: Config) => void): Promise<Snapshot> {
    return this.ordered(async generation => {
      for (let attempt = 0; ; attempt++) {
        const snapshot = this.current ?? this.accept(await this.request<Snapshot>('/api/config'), generation);
        const config = structuredClone(snapshot.config); edit(config);
        try { return this.accept(await this.request<Snapshot>('/api/config', 'PUT', { config: configurationPayload(config), revision: snapshot.revision }), generation); }
        catch (error) {
          if (!(error instanceof RequestError) || error.status !== 409 || attempt > 0) throw error;
          this.accept(await this.request<Snapshot>('/api/config'), generation);
        }
      }
    });
  }
}
