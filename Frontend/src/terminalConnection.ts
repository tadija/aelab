/** A reconnect replaces a connection owner; it never replays input or reuses a ticket. */
export class TerminalConnection<T> {
  private controller = new AbortController();
  private socket?: WebSocket;
  private connecting = false;
  constructor(private createSocket: (url: string) => WebSocket = url => new WebSocket(url)) {}
  async connect(acquire: (signal: AbortSignal) => Promise<T>, address: (ticket: T) => string, setup: (socket: WebSocket, ticket: T) => void) {
    if (this.controller.signal.aborted || this.socket || this.connecting) return;
    this.connecting = true;
    const ticket = await acquire(this.controller.signal);
    if (this.controller.signal.aborted) return;
    const socket = this.createSocket(address(ticket));
    this.socket = socket;
    socket.binaryType = 'arraybuffer';
    try { setup(socket, ticket); }
    catch (error) {
      this.close();
      throw error;
    }
  }
  close() {
    this.controller.abort();
    const socket = this.socket;
    this.socket = undefined;
    if (!socket) return;
    socket.onopen = socket.onmessage = socket.onerror = socket.onclose = null;
    socket.close();
  }
}
