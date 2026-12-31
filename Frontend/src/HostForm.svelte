<script lang="ts">
  import EntityForm from './EntityForm.svelte';
  import { untrack } from 'svelte';
  import { nameID, hostSourceName } from './model';
  import type { Host } from './model';
  import { TERMINAL_BACKGROUND, TERMINAL_FOREGROUND, terminalFontFamily, fontInstalled, installedFonts } from './terminalAppearance';
  let { existing, hostname, initialTint, commit, remove, close }: { existing?: Host; hostname?: string; initialTint?: string; commit: (item: Host) => Promise<void>; remove?: () => Promise<boolean>; close: () => void } = $props();
  const seed = untrack(() => existing);
  let name = $state(seed?.name ?? '');
  let transport = $state(seed?.transport ?? 'ssh'), daemon = $state(seed?.daemon ?? ''), destination = $state(seed?.destination ?? ''), port = $state(seed?.port?.toString() ?? '');
  let tint = $state(untrack(() => initialTint) ?? seed?.tint ?? '#2dd4bf'), background = $state(seed?.background ?? TERMINAL_BACKGROUND);
  let foreground = $state(seed?.foreground ?? TERMINAL_FOREGROUND), font = $state(seed?.font ?? '');
  const fonts = installedFonts();
  const OTHER = 'other:';
  let otherFont = $state(!!seed?.font && !fonts.includes(seed.font));
  const customized = $derived(background !== TERMINAL_BACKGROUND || foreground !== TERMINAL_FOREGROUND || !!font);
  function resetTerminal() { background = TERMINAL_BACKGROUND; foreground = TERMINAL_FOREGROUND; font = ''; otherFont = false; }
</script>
<EntityForm kind="hosts" {hostname} editing={!!existing} suggestedName={hostSourceName(transport, destination, daemon)} bind:name {remove} {close} submit={() => commit({ id: nameID(name), name, transport, ...(transport !== 'local' && destination ? { destination, ...(port ? { port: Number(port) } : {}) } : {}), ...(daemon ? { daemon } : {}), background, ...(foreground !== TERMINAL_FOREGROUND ? { foreground } : {}), ...(font.trim() ? { font: font.trim() } : {}), tint, ...(seed?.dockerContext ? { dockerContext: seed.dockerContext } : {}), projects: seed?.projects ?? [], services: seed?.services ?? [], tools: seed?.tools ?? [] })}>
  <label>Execution<select bind:value={transport}><option value="ssh">Remote SSH</option><option value="local">Local (this server)</option><option value="daemon">Remote daemon</option></select></label>
  {#if transport === 'ssh'}
  <label>Approved SSH alias / user@address<input required bind:value={destination} placeholder="dev-server" /></label>
  <label>Port (optional)<input type="number" min="1" max="65535" bind:value={port} /></label>
  {:else if transport === 'daemon'}<label>Paired connection ID<input required bind:value={daemon} /></label>{:else}<small>Runs under the aelab process account.</small>{/if}
  <div class="color-row">
    <label class="inline-field" title="Host tint">Tint<input type="color" aria-label="Host tint" bind:value={tint} /></label>
    <label class="inline-field" title="Terminal background">Back<input type="color" aria-label="Terminal background" bind:value={background} /></label>
    <label class="inline-field" title="Terminal foreground">Front<input type="color" aria-label="Terminal foreground" bind:value={foreground} /></label>
  </div>
  <div class="label-row"><label for="terminal-font">Terminal font</label>{#if customized}<button type="button" title="Reset terminal colors and font" onclick={resetTerminal}>Reset</button>{/if}</div>
  <select id="terminal-font" value={otherFont ? OTHER : font} onchange={event => { const value = event.currentTarget.value; otherFont = value === OTHER; font = otherFont ? '' : value; }}>
    <option value="">System monospace</option>{#each fonts as name}<option value={name}>{name}</option>{/each}<option value={OTHER}>Other…</option>
  </select>
  {#if otherFont}<input class="other-font" aria-label="Font name" placeholder="Font name" maxlength="64" autocomplete="off" spellcheck="false" bind:value={font} />{/if}
  {#if font.trim() && !fontInstalled(font.trim())}<small role="status">Not found on this device, so terminals here use the default font.</small>{/if}
  <div class="terminal-preview" role="img" aria-label="Terminal preview" style:background style:color={foreground} style:font-family={terminalFontFamily(font.trim())}><span>~/work $ echo "0O 1lI {'{}'} => 42"</span></div>
</EntityForm>
