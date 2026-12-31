/** Terminal colors and font; hosts may override each of them. */
export const TERMINAL_BACKGROUND = '#0b0f0d', TERMINAL_FOREGROUND = '#d8e6df';
const defaultFamily = 'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace';
const commonFonts = ['Berkeley Mono', 'CaskaydiaMono Nerd Font', 'Cascadia Code', 'Cascadia Mono', 'Consolas', 'Courier New', 'DejaVu Sans Mono', 'Fira Code', 'FiraCode Nerd Font', 'Geist Mono', 'Hack', 'Hack Nerd Font', 'IBM Plex Mono', 'Inconsolata', 'Iosevka', 'JetBrains Mono', 'JetBrainsMono Nerd Font', 'Liberation Mono', 'Menlo', 'MesloLGS Nerd Font', 'Monaco', 'Noto Sans Mono', 'Roboto Mono', 'SF Mono', 'Source Code Pro', 'Ubuntu Mono'];

/** The same rule as the server: one plain family name, which also makes it safe to quote in CSS. */
export function validFont(name: string): boolean { return name.length <= 64 && /^[\p{L}\p{N}][\p{L}\p{N} ._+-]*$/u.test(name); }
export function terminalFontFamily(font?: string): string {
  return font && validFont(font) ? `"${font}", ${defaultFamily}` : defaultFamily;
}
let canvas: CanvasRenderingContext2D | null | undefined;
/** Fonts come from the device showing the page. A missing one takes the width of each generic fallback. */
export function fontInstalled(font: string): boolean {
  canvas ??= document.createElement('canvas').getContext('2d');
  if (!canvas || !validFont(font)) return false;
  const width = (family: string) => { canvas!.font = `72px ${family}`; return canvas!.measureText('mmmmWWWiiill.,').width; };
  return width(`"${font}", serif`) !== width('serif') || width(`"${font}", monospace`) !== width('monospace');
}
export function installedFonts(): string[] { return commonFonts.filter(fontInstalled); }
