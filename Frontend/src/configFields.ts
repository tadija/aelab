import { nameID } from './model';
import { TERMINAL_BACKGROUND, TERMINAL_FOREGROUND } from './terminalAppearance';
import type { JsonNode, JsonPath } from './jsonTree';
/** What the tree editor offers for the main configuration. The server still validates every save. */
export type Field = { initial: unknown; required?: true; options?: string[]; color?: true };
const text: Field = { initial: '' }, name: Field = { initial: '', required: true }, list: Field = { initial: [] }, flag: Field = { initial: true };
const fields: Record<string, Record<string, Field>> = {
  root: { version: { initial: 1, required: true }, hosts: { initial: [], required: true }, tools: list, paths: list, ttyButtons: list },
  hosts: { name, transport: { initial: 'ssh', options: ['ssh', 'local', 'daemon'] }, destination: text, port: { initial: 22 }, daemon: text, tint: { initial: '#2dd4bf', color: true }, background: { initial: TERMINAL_BACKGROUND, color: true }, foreground: { initial: TERMINAL_FOREGROUND, color: true }, font: text, dockerContext: text, projects: list, services: list, tools: list },
  projects: { name, dir: name, session: text },
  services: { name, provider: { initial: 'systemd', required: true, options: ['systemd', 'launchd', 'docker', 'compose'] }, target: name, directory: text, files: list, environmentFile: text, plist: text, logFiles: list, userUnit: flag, sudo: flag },
  tools: { name, executable: name, arguments: { initial: [], required: true }, altArguments: list, yoloArguments: list, directory: text },
  ttyButtons: { key: name, label: name },
};
const singular: Record<string, string> = { hosts: 'host', projects: 'project', services: 'service', tools: 'tool', ttyButtons: 'button', paths: 'path', files: 'file', logFiles: 'log file', arguments: 'argument', altArguments: 'argument', yoloArguments: 'argument' };
const isToolSelection = (path: JsonPath) => path.length >= 3 && path[0] === 'hosts' && path[2] === 'tools';

export function fieldsAt(path: JsonPath): Record<string, Field> {
  if (!path.length) return fields.root;
  return typeof path.at(-1) === 'number' && !isToolSelection(path) ? fields[path.at(-2) as string] ?? {} : {};
}
export function fieldAt(path: JsonPath, root: JsonNode): Field | undefined {
  if (isToolSelection(path) && path.length === 4) return { initial: '', options: toolIDs(root) };
  return typeof path.at(-1) === 'string' ? fieldsAt(path.slice(0, -1))[path.at(-1) as string] : undefined;
}
/** Keys a form does not know, perhaps from a newer version, so saving the form keeps them. */
export function unknownFields(kind: 'hosts' | 'projects' | 'services' | 'tools', item: object): Record<string, unknown> {
  return Object.fromEntries(Object.entries(item).filter(([key]) => key !== 'id' && !(key in fields[kind])));
}
export function toolIDs(root: JsonNode): string[] {
  const tools = root.items.find(item => item.key === 'tools')?.node.items ?? [];
  return tools.map(item => nameID(String(item.node.items.find(child => child.key === 'name')?.node.value ?? ''))).filter(Boolean);
}
export function entryName(path: JsonPath): string { return singular[path.at(-1) as string] ?? 'entry'; }
/** A new list entry with its required fields, or undefined when every choice is already used. */
export function newEntry(path: JsonPath, root: JsonNode, node: JsonNode): unknown {
  if (isToolSelection(path)) return toolIDs(root).find(id => !node.items.some(item => item.node.value === id));
  const entry = fields[path.at(-1) as string];
  if (!entry) return '';
  return { ...Object.fromEntries(Object.entries(entry).filter(([, field]) => field.required).map(([key, field]) => [key, field.initial])), ...(path.at(-1) === 'hosts' ? { transport: 'ssh', destination: '' } : {}) };
}
