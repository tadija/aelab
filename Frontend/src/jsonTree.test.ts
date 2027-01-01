import { expect, it } from 'vitest';
import { addItem, itemName, moveItem, parseTree, removeItem, setValue, type JsonNode, type JsonPath } from './jsonTree';
import { fieldAt, fieldsAt, newEntry, unknownFields } from './configFields';
const source = `{
  "version" : 1,
  "hosts": [
    {
      "name": "a \\"quoted\\" } ]",
      "tools": ["codex", "pi"]
    },
    {"name":"b","tools":[]}
  ],
  "ttyButtons": [
    {"key":"alt","label":"Alt"},
    {"key":"up","label":"Up"}
  ],
  "tools": [{"name":"Codex","executable":"codex"},{"name":"pi","executable":"pi"}],
  "paths": []
}
`;
const at = (text: string, path: JsonPath): JsonNode => path.reduce<JsonNode>((node, key) => typeof key === 'number' ? node.items[key].node : node.items.find(item => item.key === key)!.node, parseTree(text));

it('edits a value without touching any other text', () => {
  expect(setValue(source, at(source, ['hosts', 0, 'name']), 'new "name"')).toBe(source.replace('"a \\"quoted\\" } ]"', '"new \\"name\\""'));
  expect(setValue(source, at(source, ['version']), 2)).toBe(source.replace('"version" : 1', '"version" : 2'));
});
it('keeps each list in its own inline or multiline style', () => {
  expect(removeItem(source, at(source, ['ttyButtons']), 0)).toBe(source.replace('    {"key":"alt","label":"Alt"},\n', ''));
  expect(moveItem(source, at(source, ['hosts', 0, 'tools']), 0, 1)).toBe(source.replace('["codex", "pi"]', '["pi", "codex"]'));
  expect(removeItem(source, at(source, ['hosts', 0, 'tools']), 1)).toBe(source.replace('["codex", "pi"]', '["codex"]'));
  expect(addItem(source, at(source, ['paths']), '/opt/bin')).toBe(source.replace('"paths": []', '"paths": ["/opt/bin"]'));
});
it('indents added entries and survives add, move and remove round trips', () => {
  const entry = { name: 'c', tools: [] }, added = addItem(source, at(source, ['hosts']), entry);
  expect(added).toContain('    {"name":"b","tools":[]},\n    {\n      "name": "c",\n      "tools": []\n    }\n  ],');
  expect(JSON.parse(added).hosts[2]).toEqual(entry);
  expect(removeItem(added, at(added, ['hosts']), 2)).toBe(source);
  const moved = moveItem(added, at(added, ['hosts']), 2, 0);
  expect(JSON.parse(moved).hosts.map((host: { name: string }) => host.name)).toEqual(['c', 'a "quoted" } ]', 'b']);
  expect(moveItem(moved, at(moved, ['hosts']), 0, 2)).toBe(added);
  expect(JSON.parse(addItem(source, at(source, ['hosts', 1]), '#112233', 'tint')).hosts[1].tint).toBe('#112233');
  expect(JSON.parse(addItem('{}', parseTree('{}'), [], 'hosts'))).toEqual({ hosts: [] });
});
it('rejects invalid JSON and names entries', () => {
  expect(() => parseTree('{"a":}')).toThrow();
  const root = parseTree(source), names = (key: string) => root.items.find(item => item.key === key)!.node.items.map(itemName);
  expect(names('ttyButtons')).toEqual(['Alt', 'Up']); expect(names('tools')).toEqual(['Codex', 'pi']);
});
it('offers known fields, choices and new entries by location', () => {
  const root = parseTree(source);
  expect(fieldAt(['hosts', 0, 'transport'], root)?.options).toEqual(['ssh', 'local', 'daemon']);
  expect(fieldAt(['hosts', 0, 'tools', 0], root)?.options).toEqual(['codex', 'pi']);
  expect(fieldsAt(['hosts', 0, 'services', 2]).provider.required).toBe(true); expect(fieldsAt(['hosts', 0, 'tools', 0])).toEqual({});
  expect(newEntry(['tools'], root, at(source, ['tools']))).toEqual({ name: '', executable: '', arguments: [] });
  expect(newEntry(['hosts', 1, 'tools'], root, at(source, ['hosts', 1, 'tools']))).toBe('codex');
  expect(newEntry(['hosts', 0, 'tools'], root, at(source, ['hosts', 0, 'tools']))).toBeUndefined();
});

it('finds only the keys a form does not know', () => {
  expect(unknownFields('hosts', { id: 'a', name: 'a', transport: 'local', font: 'Mono', projects: [], services: [], tools: [], later: 1 })).toEqual({ later: 1 });
  expect(unknownFields('projects', { id: 'p', name: 'p', dir: '/p', session: 's' })).toEqual({});
});
