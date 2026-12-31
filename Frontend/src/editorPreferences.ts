const wrapKey = 'aelab-editor-wrap';
const modeKey = 'aelab-editor-mode';
export type EditorMode = 'tree' | 'code';
export function editorMode(): EditorMode {
  try { return localStorage.getItem(modeKey) === 'code' ? 'code' : 'tree'; } catch { return 'tree'; }
}
export function rememberEditorMode(value: EditorMode) {
  try { localStorage.setItem(modeKey, value); } catch { /* Editing still works when storage is unavailable. */ }
}
export function editorWrap(): boolean {
  try { return localStorage.getItem(wrapKey) === '1'; } catch { return false; }
}
export function rememberEditorWrap(value: boolean) {
  try { localStorage.setItem(wrapKey, value ? '1' : '0'); } catch { /* Editing still works when storage is unavailable. */ }
}
