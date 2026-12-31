/** A JSON document with source positions, so tree edits leave all other text and formatting alone. */
export type JsonItem = { key?: string; start: number; end: number; node: JsonNode };
export type JsonNode = { kind: 'object' | 'array' | 'string' | 'number' | 'boolean' | 'null'; start: number; end: number; value?: string | number | boolean | null; items: JsonItem[] };
export type JsonPath = (string | number)[];

export function parseTree(text: string): JsonNode {
  JSON.parse(text); // Reports syntax errors; everything below can then assume valid input.
  let at = 0;
  const space = () => { while (/\s/.test(text[at] ?? '')) at++; };
  const token = (pattern: RegExp) => { pattern.lastIndex = at; const match = pattern.exec(text)![0]; at += match.length; return JSON.parse(match); };
  const string = () => token(/"(?:[^"\\]|\\.)*"/y) as string;
  function read(): JsonNode {
    space();
    const start = at, open = text[at];
    if (open !== '{' && open !== '[') {
      const value = open === '"' ? string() : token(/[^\s,\]}]+/y);
      return { kind: value === null ? 'null' : typeof value as 'string' | 'number' | 'boolean', start, end: at, value, items: [] };
    }
    const items: JsonItem[] = [];
    for (at++, space(); text[at] !== '}' && text[at] !== ']'; space()) {
      if (text[at] === ',') { at++; space(); }
      const start = at; let key: string | undefined;
      if (open === '{') { key = string(); space(); at++; }
      const node = read();
      items.push({ ...(key === undefined ? {} : { key }), start, end: node.end, node });
    }
    at++;
    return { kind: open === '{' ? 'object' : 'array', start, end: at, items };
  }
  return read();
}

const replace = (text: string, node: JsonNode, value: string) => text.slice(0, node.start) + value + text.slice(node.end);
const lineIndent = (text: string, at: number) => text.slice(text.lastIndexOf('\n', at - 1) + 1).match(/^[ \t]*/)![0];
const sources = (text: string, node: JsonNode) => node.items.map(item => text.slice(item.start, item.end));

/** Rebuild one container from its items' own source text, keeping its inline or multiline style. */
function rebuild(text: string, node: JsonNode, parts: string[]): string {
  const [open, close] = node.kind === 'object' ? '{}' : '[]';
  if (!parts.length) return replace(text, node, open + close);
  if (!text.slice(node.start, node.end).includes('\n') && parts.every(part => !part.includes('\n'))) return replace(text, node, open + parts.join(', ') + close);
  const base = lineIndent(text, node.start), child = childIndent(text, node);
  return replace(text, node, `${open}\n${parts.map(part => child + part).join(',\n')}\n${base}${close}`);
}
function childIndent(text: string, node: JsonNode): string {
  const first = node.items[0];
  return first && text.slice(node.start, first.start).includes('\n') ? lineIndent(text, first.start) : lineIndent(text, node.start) + '  ';
}
export function setValue(text: string, node: JsonNode, value: unknown): string { return replace(text, node, JSON.stringify(value)); }
export function removeItem(text: string, node: JsonNode, index: number): string {
  return rebuild(text, node, sources(text, node).filter((_, position) => position !== index));
}
export function moveItem(text: string, node: JsonNode, from: number, to: number): string {
  const parts = sources(text, node); parts.splice(to, 0, ...parts.splice(from, 1));
  return rebuild(text, node, parts);
}
export function addItem(text: string, node: JsonNode, value: unknown, key?: string): string {
  const source = JSON.stringify(value, null, 2).replaceAll('\n', '\n' + childIndent(text, node));
  return rebuild(text, node, [...sources(text, node), key === undefined ? source : `${JSON.stringify(key)}: ${source}`]);
}
/** Display name of a list entry: its own name, label or key. */
export function itemName(item: JsonItem, index: number): string {
  if (item.key !== undefined) return item.key;
  for (const key of ['name', 'label', 'key']) {
    const value = item.node.items.find(child => child.key === key)?.node.value;
    if (typeof value === 'string' && value.trim()) return value;
  }
  return `${index + 1}`;
}
