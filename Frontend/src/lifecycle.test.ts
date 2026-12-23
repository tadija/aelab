import { afterEach, expect, it, vi } from 'vitest';
import { Resources } from './resources';
import { Requests, isAbortError } from './requests';
import { TerminalConnection } from './terminalConnection';
import { dashboardLifecycle } from './dashboardLifecycle';
import { RefreshQueue } from './refreshQueue';

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>(done => resolve = done);
  return { promise, resolve };
}
afterEach(() => vi.useRealTimers());

it('aborts logout requests and rejects late old-session replies including 401', async () => {
  const response = deferred<Response>();
  let signal: AbortSignal | undefined;
  const unauthorized = vi.fn();
  const requests = new Requests(() => 'csrf', unauthorized, vi.fn((_url, init) => {
    signal = init?.signal as AbortSignal;
    return response.promise;
  }));
  const pending = requests.request('/api/config');
  const caught = pending.catch(error => error);
  requests.invalidate();
  expect(signal?.aborted).toBe(true);
  response.resolve(new Response(JSON.stringify({ error: { message: 'old session' } }), { status: 401 }));
  const error = await caught;
  expect(isAbortError(error)).toBe(true);
  expect(isAbortError(new Error('Server is offline'))).toBe(false);
  expect(unauthorized).not.toHaveBeenCalled();
});

it('invalidates concurrent reads on a current unauthorized response', async () => {
  const unauthorized = vi.fn();
  const requests = new Requests(() => '', unauthorized, vi.fn(async () => new Response('{"error":{"message":"Sign in"}}', { status: 401 })));
  await expect(requests.request('/api/config')).rejects.toHaveProperty('status', 401);
  expect(unauthorized).toHaveBeenCalledOnce();
});

it('does not create a socket or mutate terminal state after ticket cancellation', async () => {
  const ticket = deferred<{ ticket: string }>();
  const create = vi.fn(); const setup = vi.fn();
  const connection = new TerminalConnection<{ ticket: string }>(create);
  let signal!: AbortSignal;
  const pending = connection.connect(value => { signal = value; return ticket.promise; }, value => value.ticket, setup);
  connection.close(); ticket.resolve({ ticket: 'late' }); await pending;
  expect(signal.aborted).toBe(true);
  expect(create).not.toHaveBeenCalled(); expect(setup).not.toHaveBeenCalled();
});

it('reconnect owns a new socket and ticket and teardown detaches handlers exactly once', async () => {
  const first = { close: vi.fn(), onmessage: vi.fn() } as unknown as WebSocket;
  const second = { close: vi.fn() } as unknown as WebSocket;
  const acquire = vi.fn(async () => 'ticket');
  const create = vi.fn().mockReturnValueOnce(first).mockReturnValueOnce(second);
  const connection = new TerminalConnection<string>(create);
  await connection.connect(acquire, value => value, socket => socket.onmessage = vi.fn());
  connection.close(); connection.close();
  expect(first.onmessage).toBeNull(); expect(first.close).toHaveBeenCalledOnce();
  const reconnect = new TerminalConnection<string>(create);
  await reconnect.connect(acquire, value => value, () => {});
  expect(acquire).toHaveBeenCalledTimes(2); expect(second.binaryType).toBe('arraybuffer');
  reconnect.close(); expect(second.close).toHaveBeenCalledOnce();
});

it('mount resources cancel timers, remove listeners and release resources once', () => {
  vi.useFakeTimers();
  const owner = new Resources(), event = new EventTarget(), called = vi.fn(), cleanup = vi.fn();
  owner.listen(event, 'change', called); owner.timeout(called, 10); owner.interval(called, 10); owner.add(cleanup);
  owner.dispose(); owner.dispose(); event.dispatchEvent(new Event('change')); vi.advanceTimersByTime(100);
  expect(called).not.toHaveBeenCalled(); expect(cleanup).toHaveBeenCalledOnce();
});

it('dashboard polling respects logout, terminal views and component teardown', async () => {
  vi.useFakeTimers(); vi.setSystemTime(new Date('2026-01-01'));
  let active = true, dashboard = true;
  const refresh = vi.fn(), pins = vi.fn(), configuration = vi.fn(), renew = vi.fn(async () => {});
  const target = new EventTarget();
  const stop = dashboardLifecycle({ active: () => active, dashboard: () => dashboard, clock: vi.fn(), refresh, pins, configuration, renew }, target, target);
  vi.advanceTimersByTime(30000);
  expect(refresh).toHaveBeenCalledTimes(2); expect(configuration).toHaveBeenCalledOnce();
  active = false; vi.advanceTimersByTime(3600000); target.dispatchEvent(new Event('keydown'));
  expect(renew).not.toHaveBeenCalled(); expect(refresh).toHaveBeenCalledTimes(2);
  active = true; dashboard = false; target.dispatchEvent(new Event('keydown'));
  expect(renew).toHaveBeenCalledOnce();
  const count = pins.mock.calls.length; stop(); vi.advanceTimersByTime(3600000); target.dispatchEvent(new Event('focus'));
  expect(pins).toHaveBeenCalledTimes(count); expect(renew).toHaveBeenCalledOnce();
});

it('runs a manual mutation refresh after an in-flight poll and coalesces automatic polls', async () => {
  const queue = new RefreshQueue(), gate = deferred<void>();
  const poll = vi.fn(() => gate.promise), manual = vi.fn(async () => {}), duplicate = vi.fn(async () => {});
  const first = queue.run('host', true, poll);
  const second = queue.run('host', false, manual);
  const third = queue.run('host', true, duplicate);
  await Promise.resolve(); expect(poll).toHaveBeenCalledOnce(); expect(manual).not.toHaveBeenCalled();
  gate.resolve(); await Promise.all([first, second, third]);
  expect(manual).toHaveBeenCalledOnce(); expect(duplicate).not.toHaveBeenCalled();
});

it('cancels a queued manual refresh at logout', async () => {
  const queue = new RefreshQueue(), gate = deferred<void>(), manual = vi.fn(async () => {});
  const first = queue.run('host', true, () => gate.promise);
  await Promise.resolve();
  const second = queue.run('host', false, manual);
  queue.invalidate(); gate.resolve(); await Promise.all([first, second]);
  expect(manual).not.toHaveBeenCalled();
});


it('forgets completed timers while retaining cleanup for pending timers', () => {
  vi.useFakeTimers();
  const owner = new Resources(), called = vi.fn();
  const clear = vi.spyOn(globalThis, 'clearTimeout');
  try {
    for (let index = 0; index < 1000; index++) owner.timeout(called, 1);
    vi.advanceTimersByTime(1);
    expect(called).toHaveBeenCalledTimes(1000);
    owner.timeout(called, 10);
    owner.dispose();
    expect(clear).toHaveBeenCalledOnce();
    vi.advanceTimersByTime(10);
    expect(called).toHaveBeenCalledTimes(1000);
  } finally { clear.mockRestore(); }
});

it('closes a socket immediately if terminal setup fails', async () => {
  const socket = { close: vi.fn() } as unknown as WebSocket;
  const connection = new TerminalConnection<string>(() => socket);
  const error = new Error('setup failed');
  await expect(connection.connect(async () => 'ticket', value => value, () => { throw error; })).rejects.toBe(error);
  expect(socket.close).toHaveBeenCalledOnce();
  expect(socket.onmessage).toBeNull();
  connection.close();
  expect(socket.close).toHaveBeenCalledOnce();
});
