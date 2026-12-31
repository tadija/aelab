<script lang="ts">
  import { tick } from 'svelte';
  import Icon from './Icon.svelte';
  import { parseTree, setValue, removeItem, moveItem, addItem, itemName, type JsonItem, type JsonNode, type JsonPath } from './jsonTree';
  import { fieldAt, fieldsAt, entryName, newEntry } from './configFields';
  import { validTint } from './model';
  let { value = $bindable(''), disabled = false, label }: { value?: string; disabled?: boolean; label: string } = $props();
  const parsed = $derived.by((): { root?: JsonNode; error?: string } => { try { return { root: parseTree(value) }; } catch (e) { return { error: String(e) }; } });
  const id = (path: JsonPath) => JSON.stringify(path);
  let tree = $state<HTMLDivElement>();
  let open = $state<Record<string, boolean>>({ [id(['hosts'])]: true });
  /** Entries are addressed by position, so keep each one's expanded state with it when positions change. */
  function renumber(parent: JsonPath, position: (index: number) => number | undefined) {
    open = Object.fromEntries(Object.entries(open).flatMap(([key, state]) => {
      const path = JSON.parse(key) as JsonPath, index = path[parent.length];
      if (typeof index !== 'number' || id(path.slice(0, parent.length)) !== id(parent)) return [[key, state]];
      const next = position(index);
      return next === undefined ? [] : [[id([...parent, next, ...path.slice(parent.length + 1)]), state]];
    }));
  }
  function remove(node: JsonNode, path: JsonPath, index: number) {
    value = removeItem(value, node, index);
    if (node.kind === 'array') renumber(path, item => item === index ? undefined : item > index ? item - 1 : item);
  }
  function move(node: JsonNode, path: JsonPath, from: number, to: number) {
    value = moveItem(value, node, from, to);
    renumber(path, item => item === from ? to : item === to ? from : item);
  }
  async function add(node: JsonNode, path: JsonPath, entry: unknown, key?: string) {
    const added = [...path, key ?? node.items.length];
    value = addItem(value, node, entry, key); open[id(path)] = true; open[id(added)] = true;
    await tick();
    const row = Array.from(tree?.querySelectorAll<HTMLElement>('[data-path]') ?? []).find(row => row.dataset.path === id(added));
    row?.scrollIntoView({ block: 'nearest' });
    row?.querySelector<HTMLElement>('input, select')?.focus({ preventScroll: true });
  }
</script>
{#snippet scalar(node: JsonNode, path: JsonPath, name: string)}
  {@const field = parsed.root && fieldAt(path, parsed.root)}
  {#if field?.options}
    <select aria-label={name} {disabled} value={node.value} onchange={event => value = setValue(value, node, event.currentTarget.value)}>
      {#each field.options.includes(String(node.value)) ? field.options : [String(node.value), ...field.options] as option}<option value={option}>{option}</option>{/each}
    </select>
  {:else if node.kind === 'boolean'}<input type="checkbox" aria-label={name} {disabled} checked={node.value === true} onchange={event => value = setValue(value, node, event.currentTarget.checked)} />
  {:else if node.kind === 'number'}<input type="number" step="any" aria-label={name} {disabled} value={node.value} oninput={event => { if (Number.isFinite(event.currentTarget.valueAsNumber)) value = setValue(value, node, event.currentTarget.valueAsNumber); }} onblur={event => event.currentTarget.value = String(node.value)} />
  {:else if node.kind === 'null'}<code>null</code>
  {:else}
    {#if field?.color}<input type="color" aria-label={`${name} color`} {disabled} value={validTint(String(node.value)) ?? '#000000'} oninput={event => value = setValue(value, node, event.currentTarget.value)} />{/if}
    <input type="text" aria-label={name} {disabled} spellcheck="false" autocapitalize="off" autocomplete="off" value={node.value} oninput={event => value = setValue(value, node, event.currentTarget.value)} />
  {/if}
{/snippet}
{#snippet children(node: JsonNode, path: JsonPath, name: string)}
  {@const known = Object.entries(fieldsAt(path))}
  {@const missing = known.filter(([key]) => !node.items.some(item => item.key === key))}
  <ul>
    {#each node.items as item, index}{@render row(item, index, node, path, name)}{/each}
    {#if node.kind === 'array'}
      {@const entry = parsed.root && newEntry(path, parsed.root, node)}
      <li class="tree-add"><button type="button" disabled={disabled || entry === undefined} title={entry === undefined ? 'Everything available is already listed' : undefined} aria-label={`Add ${entryName(path)}${name ? ` to ${name}` : ''}`} onclick={() => add(node, path, entry)}>+ {entryName(path)}</button></li>
    {:else if missing.length}
      <li class="tree-add"><select aria-label={`Add field${name ? ` to ${name}` : ''}`} {disabled} value="" onchange={event => { const key = event.currentTarget.value; event.currentTarget.value = ''; if (key) void add(node, path, fieldsAt(path)[key].initial, key); }}><option value="">+ field</option>{#each missing as [key]}<option value={key}>{key}</option>{/each}</select></li>
    {/if}
  </ul>
{/snippet}
{#snippet row(item: JsonItem, index: number, parent: JsonNode, parentPath: JsonPath, parentName: string)}
  {@const path = [...parentPath, item.key ?? index]}
  {@const title = itemName(item, index)}
  {@const name = parentName ? `${parentName} › ${title}` : title}
  {@const container = item.node.kind === 'object' || item.node.kind === 'array'}
  <li data-path={id(path)}>
    <div class="tree-line">
      {#if container}<button type="button" class="tree-name tree-toggle" aria-label={name} aria-expanded={open[id(path)] ?? false} onclick={() => open[id(path)] = !open[id(path)]}><span aria-hidden="true">{open[id(path)] ? '▾' : '▸'}</span>{title}{#if item.node.kind === 'array'}<span class="tree-count">{item.node.items.length}</span>{/if}</button>
      {:else}<span class="tree-name" class:tree-index={item.key === undefined}>{title}</span><span class="tree-value">{@render scalar(item.node, path, name)}</span>{/if}
      <span class="actions tree-actions">
        {#if parent.kind === 'array'}<button type="button" class="tree-up" disabled={disabled || index === 0} aria-label={`Move ${name} up`} title="Move up" onclick={() => move(parent, parentPath, index, index - 1)}><Icon name="chevron" /></button><button type="button" disabled={disabled || index === parent.items.length - 1} aria-label={`Move ${name} down`} title="Move down" onclick={() => move(parent, parentPath, index, index + 1)}><Icon name="chevron" /></button>{/if}
        {#if !fieldsAt(parentPath)[item.key ?? '']?.required}<button type="button" {disabled} aria-label={`Remove ${name}`} title="Remove" onclick={() => remove(parent, parentPath, index)}><Icon name="close" /></button>{/if}
      </span>
    </div>
    {#if container && open[id(path)]}{@render children(item.node, path, name)}{/if}
  </li>
{/snippet}
<div class="json-tree" role="group" aria-label={label} bind:this={tree}>
  {#if parsed.root && (parsed.root.kind === 'object' || parsed.root.kind === 'array')}{@render children(parsed.root, [], '')}
  {:else if value}<p class="error" role="alert">The tree needs valid JSON. Fix it in Code first.{#if parsed.error}<br />{parsed.error}{/if}</p>{/if}
</div>
