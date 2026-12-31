import { expect, it } from 'vitest';
import { terminalFontFamily, validFont } from './terminalAppearance';
it('accepts plain font names and falls back for anything unsafe in CSS', () => {
  for (const name of ['JetBrainsMono Nerd Font', 'M+ 1m', '源ノ角ゴシック']) expect(validFont(name)).toBe(true);
  for (const name of ['', ' Mono', 'a"b', 'a, b', 'a;b', 'url(x)', 'a\\b', 'a'.repeat(65)]) expect(validFont(name)).toBe(false);
  expect(terminalFontFamily('Fira Code')).toMatch(/^"Fira Code", ui-monospace, .*monospace$/);
  expect(terminalFontFamily('x"; color: red')).toBe(terminalFontFamily());
});
