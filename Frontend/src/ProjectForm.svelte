<script lang="ts">
  import EntityForm from './EntityForm.svelte';
  import { untrack } from 'svelte';
  import { nameID, projectSession, sourceName } from './model';
  import DirectoryField from './DirectoryField.svelte';
  import type { Project } from './model';
  let { existing, host, request, commit, close }: { existing?: Project; host: string; request: <T>(path: string) => Promise<T>; commit: (item: Project) => Promise<void>; close: () => void } = $props();
  const seed = untrack(() => existing);
  let name = $state(seed?.name ?? '');
  let directory = $state(seed?.dir ?? ''), tmux = $state(!!seed?.session);
  // A session already in use keeps its name, even when the project is renamed.
  const session = $derived(seed?.session || projectSession(name));
</script>
<EntityForm kind="projects" editing={!!existing} suggestedName={sourceName(directory)} bind:name {close} submit={() => commit({ id: nameID(name), name, dir: directory, ...(tmux ? { session } : {}) })}>
  <DirectoryField label="Absolute project directory" {host} {request} required bind:value={directory} placeholder="/srv/project" highlighted={tmux}>
    <button type="button" class="tmux-toggle" aria-pressed={tmux} title={tmux ? `Opens tmux session “${session}”` : 'Open in a tmux session'} onclick={() => tmux = !tmux}>tmux</button>
  </DirectoryField>
</EntityForm>
