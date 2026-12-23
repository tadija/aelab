import { appPath } from './basePath';
import { RequestError } from './configuration';

export function isAbortError(error: unknown): boolean {
  return error instanceof DOMException && error.name === 'AbortError';
}

/** Abort old-session requests and reject late responses, even if fetch ignores abort. */
export class Requests {
  private generation = 0;
  private pending = new Set<AbortController>();
  constructor(private csrf: () => string, private unauthorized: () => void, private transport: typeof fetch = (...args) => fetch(...args)) {}
  invalidate() {
    this.generation++;
    for (const controller of this.pending) controller.abort();
    this.pending.clear();
  }
  async request<T>(path: string, method = 'GET', body?: unknown, signal?: AbortSignal): Promise<T> {
    const generation = this.generation;
    const controller = new AbortController();
    const abort = () => controller.abort();
    signal?.addEventListener('abort', abort, { once: true });
    if (signal?.aborted) controller.abort();
    this.pending.add(controller);
    const current = () => {
      if (generation !== this.generation || controller.signal.aborted) throw new DOMException('Request cancelled', 'AbortError');
    };
    try {
      current();
      let response: Response;
      try {
        response = await this.transport(appPath(path), {
          method, signal: controller.signal,
          headers: { 'Content-Type': 'application/json', 'X-CSRF-Token': this.csrf() },
          ...(body === undefined ? {} : { body: JSON.stringify(body) }),
        });
      } catch (error) {
        current();
        throw new Error('Server is offline', { cause: error });
      }
      current();
      const result = await response.json();
      current();
      if (!response.ok) {
        if (response.status === 401) { this.invalidate(); this.unauthorized(); }
        throw new RequestError(result.error?.message ?? response.statusText, response.status);
      }
      return result;
    } finally {
      signal?.removeEventListener('abort', abort);
      this.pending.delete(controller);
    }
  }
}
