<script lang="ts">
  import { RefreshQueue } from './refreshQueue';
  import { Requests, isAbortError } from './requests';
  import { dashboardLifecycle } from './dashboardLifecycle';
  import PathLabel from './PathLabel.svelte';
  import { terminalEvents } from './terminalEvents';
  import { pinnedShortcutAction } from './pinnedShortcuts';
  import { appPath } from './basePath';
  import { onMount, tick } from 'svelte';
  import { ConfigurationClient, RequestError } from './configuration';
  import Icon from './Icon.svelte';
  import Logo from './Logo.svelte';
  import LoginForm from './LoginForm.svelte';
  import { LOCK_KEY, decodeLock, storedLock, rememberLock, type LockAppearance } from './lockState';
  import MatrixRainScreen from './matrix-rain/MatrixRainScreen.svelte';
  import Reorder from './Reorder.svelte';
  import DirectoryPicker from './DirectoryPicker.svelte';
  import { moveRow, sortable } from './rowOrder';
  import Terminal from './Terminal.svelte';
  import ConfigForm from './ConfigForm.svelte';
  import Section from './Section.svelte';
  import HostPicker from './HostPicker.svelte';
  import PinnedSessionCard from './PinnedSessionCard.svelte';
  import ProjectsSection from './ProjectsSection.svelte';
  import StatusBadge from './StatusBadge.svelte';
  import ConfigEditor from './ConfigEditor.svelte';
  import { route, terminalURL, pinnedLaunch, nameID, identify, definitionPayload, hostLocation, launchdState, serviceDiscoveryMessage, discoveryMatchesStatus, discoveryMatchesSearch, validTint, shortBuild, type PinnedSession, type ToolInventory, type Host, type Project, type Service, type Tool, type Snapshot, type Config, type Observation, type Result, type Launch, type Discovery } from './model';
  const initialLock = storedLock();
  let matrixActive = $state(!!initialLock), matrixFontSize = $state(initialLock?.fontSize ?? 20);
  let lockAppearance = $state<LockAppearance>(initialLock ?? { foreground: '#2dd4bf', background: '#15191d', theme: 'dark', fontSize: 20 });
  let unlockError = $state('');
  let unlockPrompt = $state(false), signingIn = $state(false);
  let lockLauncher = $state<HTMLButtonElement>();
  let lockPanel = $state<HTMLDivElement>();
  let authGeneration = 0;
  let version = $state(''); let build = $state('');
  let authenticated = $state(false); let loading = $state(true); let csrf = $state(''); let password = $state(''); let error = $state('');
  let snapshot = $state<Snapshot>(); let pathname = $state(location.pathname); let selected = $state(route(location.pathname).host ?? '');
  const configuration = new ConfigurationClient(request, value => snapshot = value);
  const requests = new Requests(() => csrf, clearAuthentication);
  function reportError(cause: unknown) { if (!isAbortError(cause)) error = String(cause); }
  function clearAuthentication() {
    authGeneration++; requests.invalidate(); configuration.reset(); refreshQueue.invalidate();
    pendingToolRefresh.clear();
    for (const key of Object.keys(refreshedAt)) delete refreshedAt[key];
    authenticated = false; csrf = ''; snapshot = undefined; error = ''; yolo = false;
    observations = {}; pinnedShells = {}; temporaryShells = {};
    toolInventories = {}; sectionState = {};
    pending = {}; discovering = {}; enablePending = {};
    form = undefined; editorOpen = false; log = undefined;
    launchMenu = false; directoryChoice = undefined; busyAction = '';
  }
  let enablePending = $state<Record<string, boolean>>({});
  let yolo = $state(false);
  let shellFilters = $state<Record<string, 'all' | 'pinned' | 'tmux' | 'open'>>({});
  let temporaryShells = $state<Record<string, PinnedSession[]>>({});
  let pinnedShells = $state<Record<string, PinnedSession[]>>({});
  let observations = $state<Record<string, Observation>>({}); let pending = $state<Record<string, boolean>>({});
  let now = $state(Date.now()); let hostThemes = $state<Record<string, string>>({});
  const themeKey = $derived(selected || 'overview');
  const theme = $derived(hostThemes[themeKey] ?? localStorage.getItem(`aelab-theme:${themeKey}`) ?? 'dark');
  function toggleTheme() { hostThemes[themeKey] = theme === 'dark' ? 'light' : 'dark'; localStorage.setItem(`aelab-theme:${themeKey}`, hostThemes[themeKey]); }
  let form = $state<{ kind: 'hosts' | 'projects' | 'services' | 'tools'; existing?: Host | Project | Service | Tool }>();
  let altHeld = $state(false);
  let directoryChoice = $state<{ host: string; tool: Tool; yolo: boolean; alt: boolean }>();
  let editorOpen = $state(false); let launchMenu = $state(false);
  let sectionState = $state<Record<string, Record<string, boolean>>>({});
  async function loadSections() { sectionState = await request('/api/state/sections'); }
  let stateWrites = Promise.resolve();
  function toggleSection(key: string, value: boolean) {
    const id = selected || 'overview'; sectionState[id] = { ...sectionState[id], [key]: value };
    const sections = { ...sectionState[id] };
    const generation = authGeneration;
    stateWrites = stateWrites.catch(() => {}).then(async () => { if (generation !== authGeneration) return; await request('/api/state/sections', 'PUT', { host: id, sections }); }).catch(reportError);
  }
  async function killPinned(id: string, hostID = selected) {
    if (!confirm('End this terminal and its running programs?')) return;
    try { const pin = pinnedShells[hostID]?.find(pin => pin.id === id); const path = pin?.session ? `tmux/sessions/${encodeURIComponent(pin.session)}` : `terminals/${encodeURIComponent(id)}`; const result = await request<Result>(`/api/hosts/${encodeURIComponent(hostID)}/${path}`, 'DELETE'); if (result.status) throw new Error(result.error || result.output); await refreshPins(hostID); if (pin?.session) await refresh(hostID); } catch (e) { reportError(e); }
  }
  async function renameSession(name: string) {
    const value = prompt('Rename tmux session. Existing links using the old name will need updating.', name);
    if (value === null || value === name) return;
    try { const result = await request<Result>(`/api/hosts/${encodeURIComponent(selected)}/tmux/sessions/${encodeURIComponent(name)}`, 'PATCH', { name: value }); if (result.status) throw new Error(result.error || result.output); await refresh(selected); } catch (e) { reportError(e); }
  }
  async function killSession(name: string) {
    if (!confirm(`End tmux session “${name}” on ${host?.name}? Its running programs will be terminated.`)) return;
    try { const result = await request<Result>(`/api/hosts/${encodeURIComponent(selected)}/tmux/sessions/${encodeURIComponent(name)}`, 'DELETE'); if (result.status) throw new Error(result.error || result.output); await refresh(selected); } catch (e) { reportError(e); }
  }
  let log = $state<{ title: string; content: string }>(); let busyAction = $state('');
  let launchContainer = $state<HTMLDivElement>();
  function dismissLaunch(event: PointerEvent) { if (event.target instanceof Node && !launchContainer?.contains(event.target)) launchMenu = false; }
  function toggleShells() { if (host) toggleSection('shells', !(sectionState[selected]?.shells ?? true)); }
  let discoveryView = $state<Record<string, boolean>>({});
  function showingDiscovery(kind: 'tools' | 'services') { return discoveryView[`${selected}:${kind}`] ?? false; }
  function toggleDiscovery(kind: 'tools' | 'services') {
    discoveryView[`${selected}:${kind}`] = !showingDiscovery(kind);
    if (sectionState[selected]?.[kind] === false) toggleSection(kind, true);
  }
  let discoveryStatus = $state('running');
  let discoverySearch = $state('');
  let toolInventories = $state<Record<string, ToolInventory>>({});
  let discovering = $state<Record<string, boolean>>({});
  const pendingToolRefresh = new Set<string>();
  async function discoverTools(id: string, force = false) {
    if (discovering[id]) { if (force) pendingToolRefresh.add(id); return; }
    const generation = authGeneration;
    discovering[id] = true;
    try {
      const inventory = await request<ToolInventory>(`/api/hosts/${encodeURIComponent(id)}/tools`, force ? 'POST' : 'GET');
      if (generation === authGeneration) toolInventories[id] = { ...inventory, tools: inventory.tools.map(row => ({ ...row, tool: identify(row.tool) })) };
    }
    catch (e) { reportError(e); } finally {
      discovering[id] = false;
      if (generation === authGeneration && pendingToolRefresh.delete(id)) void discoverTools(id, true);
    }
  }
  function toolDiscovery(tool: Tool) { return toolInventories[selected]?.tools.find(row => row.tool.id === tool.id); }
  function toolState(tool: Tool) { return toolDiscovery(tool)?.state ?? 'checking'; }
  async function toggleTool(id: string) {
    const hostID = selected, key = `${hostID}:tools:${id}`;
    if (enablePending[key]) return;
    const enabled = !snapshot!.config.hosts.find(h => h.id === hostID)!.tools.includes(id);
    enablePending[key] = true;
    try {
      await configuration.update(config => {
        const h = config.hosts.find(h => h.id === hostID);
        if (!h || !config.tools.some(item => item.id === id)) throw new Error('Host or definition was removed. Reload configuration.');
        h.tools = enabled ? [...new Set([...h.tools, id])] : h.tools.filter(value => value !== id);
      });
    } catch (e) { reportError(e); } finally { enablePending[key] = false; }
  }
  let hostTints = $state<Record<string, string>>({});
  function tintFor(item?: Host) { return item ? validTint(hostTints[item.id] ?? localStorage.getItem(`aelab-tint:${item.id}`) ?? item.tint) : undefined; }
  const DEFAULT_TINT = '#2dd4bf';
  // The picker previews every intermediate color; save only the final one.
  async function saveTint(id: string, value: string) {
    if (!id || !validTint(value)) return;
    try {
      await configuration.update(config => {
        const item = config.hosts.find(item => item.id === id);
        if (!item) throw new Error('Host was removed. Reload configuration.');
        item.tint = value;
      });
      hostTints[id] = value; localStorage.setItem(`aelab-tint:${id}`, value);
    } catch (e) { delete hostTints[id]; reportError(e); }
  }
  $effect(() => {
    const tint = matrixActive ? lockAppearance.foreground : hostTint;
    if ((selected || matrixActive) && tint) document.documentElement.style.setProperty('--accent', tint);
    else document.documentElement.style.setProperty('--accent', 'var(--muted)');
  });
  const parsed = $derived(route(pathname));
  const host = $derived(snapshot?.config.hosts.find(h => h.id === selected));
  const tools = $derived((snapshot?.config.tools ?? []).filter(tool => host?.tools.includes(tool.id)));
  const hostTint = $derived(tintFor(host));
  const observation = $derived(observations[selected]);
  const filteredDiscovery = $derived((observation?.discovered ?? []).filter(item => discoveryMatchesStatus(item, discoveryStatus) && discoveryMatchesSearch(item, discoverySearch) && !host?.services.some(service => service.provider === item.provider && service.target === item.target)));
  const discoveryStates = $derived([...new Set((observation?.discovered ?? []).map(item => item.state))].filter(state => state !== 'running').sort());
  const config = $derived(snapshot?.config);
  const terminalLaunch = $derived.by(() => {
    const query = new URLSearchParams(location.search);
    return { host: parsed.host ?? '', project: query.get('project') ?? parsed.project, tool: query.get('tool') ?? parsed.tool, session: parsed.session, pinned: parsed.pinned, directory: query.get('directory') ?? undefined, persistent: query.has('persistent') ? query.get('persistent') === '1' : undefined, yolo: query.get('yolo') === '1', alt: query.get('alt') === '1', window: parsed.window } satisfies Launch;
  });
  $effect(() => { document.documentElement.dataset.theme = matrixActive ? lockAppearance.theme : theme; });
  $effect(() => { if (!parsed.terminal) document.title = host ? `${host.name}@aelab` : 'aelab'; });
  function request<T>(path: string, method = 'GET', body?: unknown, signal?: AbortSignal): Promise<T> {
    return requests.request<T>(path, method, body, signal);
  }
  async function refreshConfig() { await configuration.load(); }
  async function dismissLock() {
    authGeneration++; password = ''; unlockError = ''; unlockPrompt = false; matrixActive = false;
    rememberLock(); await tick(); lockLauncher?.focus({ preventScroll: true });
  }
  async function completeLogin(session: { csrf: string; version: string; build: string }, generation: number, unlock = false) {
    if (generation !== authGeneration) return;
    const wasLocked = matrixActive;
    csrf = session.csrf; version = session.version; build = session.build; authenticated = true;
    await refreshConfig(); if (!parsed.terminal) await loadSections();
    if (generation !== authGeneration) return;
    authGeneration++; error = '';
    if (!wasLocked || unlock) password = '';
    if (!parsed.terminal) { if (selected) void refresh(selected); else refreshOverview(); }
    if (wasLocked && unlock) await dismissLock();
  }
  async function login(event: SubmitEvent) {
    event.preventDefault(); if (signingIn) return;
    const generation = authGeneration;
    error = ''; unlockError = ''; signingIn = true;
    try {
      if (matrixActive && authenticated) {
        await request('/api/auth/session/verify', 'POST', { password });
        if (generation === authGeneration) await dismissLock();
      } else { await completeLogin(await request<{ csrf: string; version: string; build: string }>('/api/auth/session', 'POST', { password }), generation, matrixActive); }
    } catch (e) { if (!isAbortError(e)) { if (matrixActive) unlockError = String(e); else error = String(e); } } finally { signingIn = false; }
  }
  async function changePassword(current: string, replacement: string) {
    await request('/api/auth/password', 'POST', { password: current, replacement });
    clearAuthentication(); password = '';
  }
  let screensaver = $state<LockAppearance>();
  function startScreensaver() {
    screensaver = { foreground: hostTint ?? (theme === 'dark' ? '#2dd4bf' : '#0f766e'), background: getComputedStyle(document.documentElement).getPropertyValue('--bg').trim(), theme: theme === 'light' ? 'light' : 'dark', fontSize: matrixFontSize };
  }
  function applyLock(appearance: LockAppearance) {
    screensaver = undefined; authGeneration++; lockAppearance = appearance; matrixFontSize = appearance.fontSize;
    matrixActive = true; unlockPrompt = false; password = ''; unlockError = '';
    shortcutDigits = ''; clearTimeout(shortcutTimer); launchMenu = false;
  }
  async function showUnlock() {
    unlockPrompt = !unlockPrompt; password = ''; unlockError = ''; await tick();
    lockPanel?.querySelector<HTMLInputElement>('input[type="password"]')?.focus({ preventScroll: true });
  }
  function lock() {
    const appearance: LockAppearance = { foreground: hostTint ?? (theme === 'dark' ? '#2dd4bf' : '#0f766e'), background: getComputedStyle(document.documentElement).getPropertyValue('--bg').trim(), theme: theme === 'light' ? 'light' : 'dark', fontSize: matrixFontSize };
    applyLock(appearance); rememberLock(appearance);
  }
  async function logout() { try { await request('/api/auth/session', 'DELETE'); clearAuthentication(); } catch (e) { reportError(e); } }
  async function refreshPins(id: string) {
    try {
      const [pins, temporary] = await Promise.all([request<PinnedSession[]>(`/api/hosts/${encodeURIComponent(id)}/terminals`), request<PinnedSession[]>(`/api/hosts/${encodeURIComponent(id)}/temporary-terminals`)]);
      pinnedShells[id] = pins; temporaryShells[id] = temporary;
    }
    catch (e) { reportError(e); }
  }
  function refreshAllPins() { for (const h of config?.hosts ?? []) void refreshPins(h.id); }
  const refreshedAt: Record<string, number> = {};
  const refreshQueue = new RefreshQueue();
  function refreshOverview() { for (const h of config?.hosts ?? []) void refresh(h.id, true); }
  async function refresh(id: string, automatic = false) {
    if (automatic && Date.now() - (refreshedAt[id] ?? 0) < 10000) return;
    return refreshQueue.run(id, automatic, async () => {
      const generation = authGeneration;
      pending[id] = true;
      if (selected === id) { void discoverTools(id); }
      try {
        await Promise.all([
          request<Observation>(`/api/hosts/${encodeURIComponent(id)}/status`).then(status => observations[id] = status),
          refreshPins(id),
          // Keep manual refresh feedback visible even when a host responds immediately.
          ...(automatic ? [] : [new Promise<void>(resolve => setTimeout(resolve, 300))]),
        ]);
      }
      catch (e) { reportError(e); } finally { if (generation === authGeneration) refreshedAt[id] = Date.now(); pending[id] = false; }
    });
  }
  function choose(id: string) { discoverySearch = ''; selected = id; launchMenu = false; history.pushState({}, '', appPath(id ? `/hosts/${encodeURIComponent(id)}/` : '/')); pathname = location.pathname; if (id) void refresh(id); else refreshOverview(); }
  async function save(updated: Config, revision = snapshot!.revision) {
    const previous = snapshot!.config;
    const oldHost = form?.kind === 'hosts' ? form.existing as Host | undefined : undefined;
    const newHost = oldHost ? updated.hosts.find(item => !previous.hosts.some(old => old.id === item.id)) : undefined;
    const saved = await configuration.replace(updated, revision);
    if (oldHost && newHost) {
      for (const prefix of ['aelab-theme:', 'aelab-tint:']) { const value = localStorage.getItem(prefix + oldHost.id); if (value !== null) { localStorage.setItem(prefix + newHost.id, value); localStorage.removeItem(prefix + oldHost.id); } }
      const cwdPrefix = `aelab-tty-cwd-background:${oldHost.id}:`;
      for (const key of Object.keys(localStorage).filter(key => key.startsWith(cwdPrefix))) { localStorage.setItem(`aelab-tty-cwd-background:${newHost.id}:` + key.slice(cwdPrefix.length), localStorage.getItem(key)!); localStorage.removeItem(key); }
      hostThemes[newHost.id] = hostThemes[oldHost.id] ?? localStorage.getItem(`aelab-theme:${newHost.id}`) ?? 'dark';
      if (sectionState[oldHost.id]) { sectionState[newHost.id] = sectionState[oldHost.id]; delete sectionState[oldHost.id]; }
      if (selected === oldHost.id) choose(newHost.id);
    }
    if (saved.config.tools.some(item => !previous.tools.some(old => old.id === item.id))) discoveryView[`${selected}:tools`] = true;
    const connection = (config: Config) => { const h = config.hosts.find(h => h.id === selected); return [h?.destination, h?.port, h?.transport]; };
    if (selected && JSON.stringify([previous.tools, previous.paths, connection(previous)]) !== JSON.stringify([saved.config.tools, saved.config.paths, connection(saved.config)])) { void discoverTools(selected, true); }
    if (selected && previous.hosts.find(host => host.id === selected)?.dockerContext !== saved.config.hosts.find(host => host.id === selected)?.dockerContext) void refresh(selected);
    for (const item of saved.config.hosts) {
      if (item.tint !== previous.hosts.find(h => h.id === item.id)?.tint && validTint(item.tint)) {
        hostTints[item.id] = item.tint!; localStorage.setItem(`aelab-tint:${item.id}`, item.tint!);
      }
    }
  }
  let reordering = $state(false);
  async function reorderRows(kind: 'hosts' | 'projects' | 'services' | 'tools', id: string, target: string) {
    if (reordering || id === target) return;
    const hostID = selected; reordering = true;
    try {
      await configuration.update(config => {
        const rows: { id: string }[] | undefined = kind === 'hosts' || kind === 'tools' ? config[kind] : config.hosts.find(h => h.id === hostID)?.[kind];
        if (!rows || !moveRow(rows, id, target)) throw new Error('Row was removed. Reload configuration.');
      });
    } catch (e) { reportError(e); } finally { reordering = false; }
  }
  async function remove(kind: 'hosts' | 'projects' | 'services' | 'tools', id: string): Promise<boolean> {
    const shared = kind === 'tools';
    if (shared && host?.transport !== 'local') return false;
    if (shared && !confirm(`Delete this shared tool definition from all hosts? Files and running programs are kept. Use Discovery to disable it only on one host.`)) return false;
    if (!shared && !confirm(kind === 'hosts' ? `Delete host “${id}” and its projects, services and enabled selections? Running programs are not stopped.` : `Delete ${kind} entry “${id}”? This changes configuration only.`)) return false;
    try {
      const updated = structuredClone($state.snapshot(snapshot!.config));
      const rows = (kind === 'hosts' ? updated.hosts : shared ? updated.tools : updated.hosts.find(h => h.id === selected)![kind]) as { id: string }[]; const index = rows.findIndex(x => x.id === id); if (index < 0) throw new Error("Entry no longer exists"); rows.splice(index, 1);
      if (shared) for (const h of updated.hosts) h.tools = h.tools.filter(value => value !== id);
      await save(updated);
      if (kind === "hosts" && selected === id) choose('');
      return true;
    } catch (e) { reportError(e); return false; }
  }
  async function serviceAction(service: Service, operation: string) {
    if (!['status', 'logs'].includes(operation) && !confirm(`${operation} ${service.provider} ${service.target} on ${host?.name}?`)) return;
    busyAction = service.id; error = '';
    try {
      const read = ['status', 'logs'].includes(operation);
      const path = `/api/hosts/${encodeURIComponent(selected)}/services/${encodeURIComponent(service.id)}`;
      const result = await request<Result>(path + (read ? operation === 'logs' ? '/logs' : '' : '/actions'), read ? 'GET' : 'POST', read ? undefined : { action: operation });
      log = { title: `${host?.name} · ${service.name} · ${operation}`, content: `${result.output}${result.error ? '\n' + result.error : ''}${result.truncated ? '\n[output truncated]' : ''}` };
      if (result.status) error = ['docker', 'compose'].includes(service.provider) ? serviceDiscoveryMessage('docker', result) : `Command exited ${result.status}`; else if (!['status', 'logs'].includes(operation)) await refresh(selected);
    } catch (e) { reportError(e); } finally { busyAction = ''; }
  }
  function open(launch: Omit<Launch, 'host'>) {
    window.open(terminalURL({ ...launch, host: selected }), '_blank', 'noopener');
  }
  function openTool(tool: Tool, alt = false) {
    if (yolo && tool.yoloArguments === undefined) return;
    if (tool.directory) open({ tool: tool.id, yolo, alt });
    else directoryChoice = { host: selected, tool, yolo, alt };
  }
  async function curate(item: Discovery) {
    form = { kind: 'services', existing: undefined };
    // Pin uses the regular editor; all discovered candidates still require an explicit validated save.
    const id = nameID(item.target);
    const service: Service = { id, name: item.target, provider: item.provider, target: item.target };
    const updated = structuredClone($state.snapshot(snapshot!.config)); updated.hosts.find(h => h.id === selected)!.services.push(service);
    try { await save(updated); form = { kind: 'services', existing: service }; } catch (e) { reportError(e); form = undefined; }
  }
  function nativeState(service: Service): string {
    const value = observation?.curated[service.id];
    if (!value) return 'unknown';
    if (service.provider === 'launchd') return launchdState(value, observation?.discovered.find(item => item.provider === 'launchd' && item.target === service.target)?.state);
    if (value.status !== 0 && ['docker', 'compose'].includes(service.provider) && serviceDiscoveryMessage('docker', value) === 'Docker engine unavailable') return 'engine-offline';
    if (value.status !== 0) return value.status === 124 ? 'timeout' : value.error.includes('Permission') || value.error.includes('permission') ? 'permission-denied' : 'unavailable';
    if (service.provider === 'systemd') return value.output.match(/^ActiveState=(.+)$/m)?.[1] ?? 'unknown';
    if (service.provider === 'docker') { try { return JSON.parse(value.output).Status ?? 'unknown'; } catch { return 'unknown'; } }
    return observation?.discovered.find(d => d.provider === 'compose' && d.target === service.target)?.state ?? 'inspect status';
  }
  function hostState(id: string) { return observations[id] ? (observations[id].reachable ? 'reachable' : 'unreachable') : 'checking'; }
  function stale(item?: Observation) { return !item || now - Date.parse(item.checked) > item.staleAfterSeconds * 1000; }
  const allPins = $derived((config?.hosts ?? []).flatMap(host => (pinnedShells[host.id] ?? []).map(pin => ({ host, pin }))).map((entry, index) => ({ ...entry, number: index + 1 })));
  const shortcutPins = $derived(selected ? (pinnedShells[selected] ?? []).map(pin => ({ host: selected, pin, number: pin.number })) : allPins.map(entry => ({ ...entry, host: entry.host.id })));
  let shortcutDigits = ''; let shortcutTimer: ReturnType<typeof setTimeout>;
  function pinnedShortcut(event: KeyboardEvent) {
    if (matrixActive || screensaver || parsed.terminal || !authenticated || form || editorOpen || launchMenu || event.ctrlKey || event.metaKey || event.altKey || event.shiftKey || event.repeat) return;
    const target = event.target;
    if (target instanceof Element && target.closest('input,textarea,select,button,a,[contenteditable]')) return;
    if (!/^[0-9]$/.test(event.key) && !(event.key === 'Enter' && shortcutDigits)) { clearTimeout(shortcutTimer); shortcutDigits = ''; return; }
    event.preventDefault(); clearTimeout(shortcutTimer);
    if (event.key !== 'Enter') shortcutDigits += event.key;
    const initialHost = selected;
    const openNumber = () => { const number = Number(shortcutDigits); shortcutDigits = ''; if (selected !== initialHost || form || editorOpen || document.activeElement?.matches('input,textarea,select,button,a,[contenteditable]')) return; const entry = shortcutPins.find(entry => entry.number === number); if (entry) window.open(terminalURL(pinnedLaunch(entry.pin)), '_blank', 'noopener'); };
    if (event.key === 'Enter') openNumber();
    else {
      const action = pinnedShortcutAction(shortcutDigits, shortcutPins.map(entry => entry.number));
      if (action === 'open') openNumber();
      else if (action === 'wait') shortcutTimer = setTimeout(openNumber, 450);
      else shortcutDigits = '';
    }
  }
  onMount(() => {
    let disposed = false;
    void (async () => {
      try { const generation = authGeneration; const session = await request<{ csrf: string; version: string; build: string }>('/api/auth/session'); if (!disposed) await completeLogin(session, generation); }
      catch (e) { if (authenticated || String(e).includes('Server is offline')) error = String(e); } finally { loading = false; }
    })();
    const stopDashboard = dashboardLifecycle({
      active: () => authenticated && !document.hidden,
      dashboard: () => !parsed.terminal,
      clock: () => now = Date.now(),
      refresh: () => { if (selected) void refresh(selected, true); else refreshOverview(); },
      pins: () => { if (selected) void refreshPins(selected); else refreshAllPins(); },
      configuration: () => { if (!form && !editorOpen) void refreshConfig().catch(reportError); },
      renew: () => request('/api/auth/session'),
    });
    const events = terminalEvents(id => { if (authenticated && !parsed.terminal && config?.hosts.some(host => host.id === id)) void refreshPins(id); });
    const storage = (event: StorageEvent) => {
      if (event.storageArea !== localStorage || event.key !== LOCK_KEY) return;
      const appearance = decodeLock(event.newValue);
      if (appearance) applyLock(appearance);
      else if (event.newValue === null && matrixActive) { void dismissLock(); }
    };
    window.addEventListener('storage', storage);
    const pop = () => { pathname = location.pathname; selected = route(location.pathname).host ?? ''; if (authenticated) { if (selected) void refresh(selected); else refreshOverview(); } }; window.addEventListener('popstate', pop);
    return () => { disposed = true; requests.invalidate(); configuration.reset(); stopDashboard(); clearTimeout(shortcutTimer); events.close(); window.removeEventListener('popstate', pop); window.removeEventListener('storage', storage); };
  });
</script>
<svelte:window onkeyup={event => altHeld = event.altKey} onblur={() => altHeld = false} onpointermove={event => altHeld = event.altKey} onpointerdown={dismissLaunch} onkeydown={event => { altHeld = event.altKey; if (event.key === 'Escape') { launchMenu = false; shortcutDigits = ''; clearTimeout(shortcutTimer); } else pinnedShortcut(event); }} />
{#if loading}<main class="loading-page"><div class="loading-state" role="status"><span class="loader" aria-hidden="true"></span><span>Loading aelab…</span></div></main>
{:else if !authenticated}
  {#if !matrixActive}<main class="login"><LoginForm bind:password {error} busy={signingIn} focus submit={login} changePassword={changePassword} screensaver={startScreensaver} /></main>{/if}
{:else if parsed.terminal && config?.hosts.find(h => h.id === parsed.host)}
  <Terminal screensaver={startScreensaver} logoColor={hostTint ?? (theme === 'dark' ? '#a4afba' : '#57534e')} tools={config.tools} launch={terminalLaunch} host={config.hosts.find(h => h.id === parsed.host)!} buttons={config.ttyButtons} {csrf} {request} />
{:else}
  <main class="dashboard">
    <div class="dashboard-content">
    <header class="topbar"><div class="brand"><label class="tint-trigger" class:disabled={!host} title={host ? 'Host tint' : 'Select a host to change its tint'}><Logo />{#key selected}<input type="color" aria-label="Host tint" disabled={!host} value={hostTint ?? DEFAULT_TINT} oninput={event => hostTints[selected] = event.currentTarget.value} onchange={event => { void saveTint(selected, event.currentTarget.value); }} />{/key}</label><h1><button title="Matrix rain" aria-label="Screensaver" onclick={startScreensaver}>aelab</button></h1></div>{#if host}<div class="host-launch"><span class="host-identity">{#if observation?.platform}<small class="host-platform label-chip">{observation.platform}</small>{/if}<button class="label-chip" title="Edit host" onclick={() => { launchMenu = false; form = { kind: 'hosts', existing: host }; }}>{observation?.hostname ?? (pending[selected] ? 'loading...' : 'Hostname unavailable')}</button></span><div class="launch-menu" bind:this={launchContainer}><button aria-label="Host launch menu" aria-expanded={launchMenu} onclick={() => launchMenu = !launchMenu}>+</button>{#if launchMenu}<div class="launch-options"><small>Sessions</small><button onclick={() => { launchMenu = false; open({}); }}>Shell</button><button onclick={() => { launchMenu = false; open({ persistent: true }); }}>tmux</button>{#each tools.filter(t => !yolo || t.yoloArguments !== undefined) as tool}<button disabled={!tool.directory && !observation?.home} class:alt-launch={altHeld && tool.altArguments !== undefined} onclick={event => { launchMenu = false; openTool(tool, event.altKey && tool.altArguments !== undefined); }}>{tool.name}{#if altHeld && tool.altArguments !== undefined}<span class="alt-label">ALT</span>{/if}</button>{/each}</div>{/if}</div><button class="yolo-toggle" aria-label="YOLO mode" title="YOLO mode for new sessions" aria-pressed={yolo} onclick={() => yolo = !yolo}>YOLO</button></div>{/if}<div class="actions"><button onclick={toggleTheme} aria-label="Toggle theme" title="Theme"><Icon name="theme" /></button><button aria-label="Configuration" title="Configuration" onclick={() => editorOpen = true}><Icon name="settings" /></button><button bind:this={lockLauncher} aria-label="Lock" title="Lock" onclick={lock}><Icon name="lock" /></button><button aria-label="Sign out" title="Exit" onclick={logout}><Icon name="logout" /></button></div></header>


    {#if error}<p class="error" role="alert">{error} <button onclick={() => error = ''}>×</button></p>{/if}
    {#if host && observation && !observation.reachable}<pre class="error" role="alert">{observation.connection.error || observation.connection.output || 'Host execution failed'}</pre>{/if}
    <HostPicker tools={config?.tools ?? []} hosts={config?.hosts ?? []} {selected} expanded={sectionState[selected]?.shells ?? true} pins={pinnedShells[selected] ?? []} temporary={temporaryShells[selected] ?? []} filter={shellFilters[selected] ?? 'all'} {observation} pending={pending[selected] ?? false} {choose} toggle={toggleShells} selectFilter={value => shellFilters[selected] = value} add={() => { launchMenu = false; form = { kind: 'hosts' }; }} {open} {killPinned} {renameSession} {killSession} />
    {#if !selected}
      <Section title="HOSTS" expanded={sectionState[selected || 'overview']?.['hosts'] ?? true} onToggle={value => toggleSection('hosts', value)}>{#snippet actions()}<button aria-label="Refresh all hosts" title="Refresh all hosts" disabled={(config?.hosts ?? []).some(h => pending[h.id])} onclick={() => { for (const h of config?.hosts ?? []) void refresh(h.id); }}><Icon name="reload" /></button>{/snippet}<ul use:sortable={{ group: 'hosts', move: (id, target) => { void reorderRows('hosts', id, target); } }}>{#each config?.hosts ?? [] as h (h.id)}<li class="managed-row" data-reorder-id={h.id}><div class="managed-content"><a class="row-title host-title" style:color={tintFor(h)} href={appPath(`/hosts/${h.id}/`)} onclick={(e) => { e.preventDefault(); choose(h.id); }}>{h.name}</a><small><span class="label-chip">{hostLocation(h)}</span></small></div><div class="actions managed-actions"><button aria-label="Edit" title="Edit" onclick={() => form = { kind: 'hosts', existing: h }}><Icon name="edit" /></button><button aria-label={`Delete host ${h.name}`} onclick={() => remove('hosts', h.id)} title="Delete"><Icon name="close" /></button></div><div class="managed-status"><StatusBadge state={hostState(h.id)} refreshing={pending[h.id]} stale={stale(observations[h.id])} /></div><Reorder id={h.id} name={h.name} group={'hosts'} rows={config?.hosts ?? []} disabled={reordering} move={(id, target) => { void reorderRows('hosts', id, target); }} /></li>{/each}</ul>{#if !config?.hosts.length}<p>Add an approved SSH destination to begin.</p>{/if}</Section>
      <Section title="SHELLS" expanded={sectionState.overview?.shells ?? true} onToggle={value => toggleSection('shells', value)}>
        <ul>{#each allPins as entry (`${entry.host.id}:${entry.pin.id}`)}<PinnedSessionCard pin={entry.pin} host={entry.host} number={entry.number} tools={config?.tools ?? []} showHost hostColor={tintFor(entry.host)} killPinned={id => killPinned(id, entry.host.id)} />{/each}</ul>
        {#if !(config?.hosts ?? []).some(h => pinnedShells[h.id]?.length)}<p class="muted">No pinned shells. Pin a terminal on any host to find it here.</p>{/if}
      </Section>
    {:else if host}
      <ProjectsSection {host} {tools} {altHeld} branches={observation?.projectBranches} expanded={sectionState[selected]?.projects ?? true} toggle={value => toggleSection('projects', value)} edit={existing => form = { kind: 'projects', existing }} remove={id => remove('projects', id)} move={(id, target) => reorderRows('projects', id, target)} {reordering} {open} {yolo} />
      <Section title="TOOLS" expanded={sectionState[selected]?.tools ?? true} onToggle={value => toggleSection('tools', value)}>{#snippet actions()}<button aria-label="Add tool" onclick={() => form = { kind: 'tools' }}>+</button><button aria-label="Discovery tools" title="All tools" aria-pressed={showingDiscovery('tools')} onclick={() => toggleDiscovery('tools')}><Icon name="filter" /></button>{#if showingDiscovery('tools')}<button aria-label="Refresh tools" title="Refresh" disabled={discovering[selected]} onclick={() => discoverTools(selected, true)}><Icon name="reload" /></button>{/if}{/snippet}
        <ul use:sortable={{ group: 'tools', move: (id, target) => { void reorderRows('tools', id, target); } }}>{#each showingDiscovery('tools') ? config?.tools ?? [] : tools as t (t.id)}<li class="managed-row" data-reorder-id={t.id}><div class="managed-content"><a class="row-title" class:alt-launch={altHeld && t.altArguments !== undefined} href={terminalURL({host: selected, tool: t.id, yolo, alt: altHeld && t.altArguments !== undefined})} aria-disabled={!host.tools.includes(t.id) || toolState(t) !== 'installed' || (yolo && t.yoloArguments === undefined)} onclick={event => { event.preventDefault(); if (host.tools.includes(t.id) && toolState(t) === 'installed') openTool(t, event.altKey && t.altArguments !== undefined); }} target="_blank" rel="noreferrer">{t.name}{#if altHeld && t.altArguments !== undefined}<span class="alt-label">ALT</span>{/if}</a><small><PathLabel path={toolDiscovery(t)?.path ?? t.executable} /></small>{#if toolDiscovery(t)?.error}<p class="error">{toolDiscovery(t)?.error}</p>{/if}</div><div class="actions managed-actions">
          <button aria-label="Edit" title="Edit global tool" onclick={() => form = { kind: 'tools', existing: t }}><Icon name="edit" /></button>{#if host.transport === 'local' && !showingDiscovery('tools')}<button aria-label="Delete tool definition" title="Delete shared definition" onclick={() => remove('tools', t.id)}><Icon name="close" /></button>{:else}<button class="selection-toggle" aria-label={`${host.tools.includes(t.id) ? 'Disable' : 'Enable'} tool ${t.name}`} aria-pressed={host.tools.includes(t.id)} title={host.tools.includes(t.id) ? 'Disable on this host' : 'Enable on this host'} disabled={enablePending[`${selected}:tools:${t.id}`] || (!host.tools.includes(t.id) && toolState(t) !== 'installed')} onclick={() => toggleTool(t.id)}><Icon name={host.tools.includes(t.id) && !showingDiscovery('tools') ? 'close' : 'validate'} /></button>{/if}</div><div class="managed-status"><StatusBadge state={toolState(t)} showInstalled={showingDiscovery('tools')} /></div><Reorder id={t.id} name={t.name} group={'tools'} rows={showingDiscovery('tools') ? config?.tools ?? [] : tools} disabled={reordering} move={(id, target) => { void reorderRows('tools', id, target); }} /></li>{/each}</ul>

      </Section>
      <Section title="SERVICES" expanded={sectionState[selected || 'overview']?.['services'] ?? true} onToggle={value => toggleSection('services', value)}>{#snippet actions()}<button aria-label="Add service" onclick={() => form = { kind: 'services' }}>+</button><button aria-label="Discovery services" title="Discovery" aria-pressed={showingDiscovery('services')} onclick={() => toggleDiscovery('services')}><Icon name="filter" /></button>{#if showingDiscovery('services')}<button aria-label="Refresh services" title="Refresh" disabled={pending[selected]} onclick={() => refresh(selected)}><Icon name="reload" /></button>{/if}{/snippet}{#if !showingDiscovery('services')}<ul use:sortable={{ group: `services:${selected}`, move: (id, target) => { void reorderRows('services', id, target); } }}>{#each host.services as s (s.id)}<li class="managed-row" data-reorder-id={s.id} class:highlight={parsed.service === s.id}><div class="managed-content"><a class="row-title" href={appPath(`/api/hosts/${selected}/services/${s.id}`)} onclick={event => { event.preventDefault(); void serviceAction(s, 'status'); }}>{s.name}</a><small><span class="label-chip">{s.provider} · {s.target}</span></small><div class="actions service-actions">{#each ['status', 'logs', 'start', 'stop', 'restart'] as op}<button disabled={busyAction === s.id || (s.provider === 'launchd' && op === 'stop' && !s.plist)} title={s.provider === 'launchd' && op === 'stop' && !s.plist ? 'Configure the plist path before stopping' : undefined} onclick={() => serviceAction(s, op)}>{op}</button>{/each}</div></div><div class="actions managed-actions"><button aria-label="Edit" title="Edit" onclick={() => form = { kind: 'services', existing: s }}><Icon name="edit" /></button><button aria-label="Delete" title="Delete" onclick={() => remove('services', s.id)}><Icon name="close" /></button></div><div class="managed-status"><StatusBadge state={nativeState(s)} stale={stale(observation)} /></div><Reorder id={s.id} name={s.name} group={`services:${selected}`} rows={host.services} disabled={reordering} move={(id, target) => { void reorderRows('services', id, target); }} /></li>{/each}</ul>
      {:else}<div class="discovery-filter"><input type="search" aria-label="Search services" placeholder="Search services…" bind:value={discoverySearch} /><label>Status<select aria-label="Discovery status" bind:value={discoveryStatus}><option value="running">Running</option><option value="all">All statuses</option>{#each discoveryStates as state}<option value={state}>{state}</option>{/each}</select></label></div><small>{filteredDiscovery.length} of {observation?.discovered.length ?? 0} entries</small>{#each [['systemd', observation?.systemd], ['launchd', observation?.launchd], ['docker', observation?.docker]] as [provider, result]}{#if result && (result as Result).status}<details class="provider-notice"><summary>{provider === 'docker' ? '' : `${provider}: `}{serviceDiscoveryMessage(provider as string, result as Result)}</summary><pre>{(result as Result).error || (result as Result).output}</pre></details>{/if}{/each}<ul>{#each filteredDiscovery as item}<li class="row" class:macos-service-discovery={observation?.platform === 'macos'}><div><span class="row-title">{item.target}</span><small><span class="label-chip">{item.provider} · {item.state} {item.composeProject ? `· ${item.composeProject}` : ''}</span></small></div><button disabled={host.services.some(s => s.provider === item.provider && s.target === item.target)} aria-label={`Pin service ${item.target}`} title="Pin service" onclick={() => curate(item)}><Icon name="validate" /></button></li>{/each}</ul>{#if !filteredDiscovery.length}<p class="muted">No available services match these filters. Try All statuses or clear the search.</p>{/if}{/if}
      </Section>
    {:else}<p>Unknown configured host.</p>{/if}
    </div>
    <footer class="muted"><a href={appPath('/')} onclick={(e) => { e.preventDefault(); choose(''); }}>aelab</a>{#if version}<span class="release-version" aria-label="Version" title={`Build ${build}`}>{version} ({shortBuild(build)})</span>{/if}<span aria-hidden="true">·</span><span>one central instance</span><span aria-hidden="true">·</span><span>local / SSH / daemon execution</span><span aria-hidden="true">·</span><span>files are the source of truth</span><span aria-hidden="true">·</span><a href={appPath('/api/docs')} target="_blank" rel="noreferrer">API</a></footer>
  </main>
{/if}
{#if form && snapshot}{@const removeHostID = form.kind === 'hosts' ? form.existing?.id : undefined}{#key form}<ConfigForm platform={observation?.platform} hostname={form.kind === 'hosts' && form.existing ? observations[form.existing.id]?.hostname : undefined} {request} {snapshot} kind={form.kind} existing={form.existing} host={selected} initialTint={form.kind === 'hosts' ? tintFor(form.existing as Host | undefined) : undefined} {save} remove={removeHostID ? () => remove('hosts', removeHostID) : undefined} prepareProject={project => request(`/api/hosts/${selected}/projects`, 'POST', definitionPayload(project)).then(() => {})} close={() => form = undefined} />{/key}{/if}
{#if log}<div class="overlay" role="presentation"><div class="dialog logs" role="dialog" tabindex="-1" aria-modal="true" aria-label={log.title}><h2>{log.title}</h2><pre>{log.content || '(no output)'}</pre><button onclick={() => log = undefined}>Close</button></div></div>{/if}

{#if editorOpen && authenticated}<ConfigEditor {request} close={() => editorOpen = false} saved={async () => { await refreshConfig(); if (!parsed.terminal) await loadSections(); if (selected && !config?.hosts.some(h => h.id === selected)) choose(''); else if (selected && !parsed.terminal) await refresh(selected); }} />{/if}


{#if directoryChoice}<DirectoryPicker host={directoryChoice.host} initial={observations[directoryChoice.host]?.home} {request} choose={path => { const choice = directoryChoice!; window.open(terminalURL({ host: choice.host, tool: choice.tool.id, yolo: choice.yolo, alt: choice.alt, directory: path }), '_blank', 'noopener'); directoryChoice = undefined; }} close={() => directoryChoice = undefined} />{/if}

{#if matrixActive}<MatrixRainScreen foreground={lockAppearance.foreground} background={lockAppearance.background} bind:fontSize={matrixFontSize}
  label="Locked aelab" actionLabel="Toggle sign-in form" description="Press Escape or click to toggle the sign-in form. Use + and - to resize the rain, and 0 to reset."
  onclose={showUnlock}>
  {#if unlockPrompt}<div bind:this={lockPanel} class="lock-login"><LoginForm bind:password error={unlockError} busy={signingIn} color={lockAppearance.foreground} focus submit={login} changePassword={changePassword} /></div>{/if}
</MatrixRainScreen>{/if}

{#if screensaver && !matrixActive}<MatrixRainScreen foreground={screensaver.foreground} background={screensaver.background} bind:fontSize={matrixFontSize} onclose={() => screensaver = undefined} />{/if}
