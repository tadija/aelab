// Host terminal colors and font on a real isolated server; base-path-smoke.py owns server and cleanup.
import { chromium } from '../../Frontend/node_modules/playwright/index.mjs';
import { expect } from '../../Frontend/node_modules/@playwright/test/index.mjs';
const origin = process.env.AELAB_TEST_ORIGIN, base = '/lab/aelab';
const browser = await chromium.launch({ headless: true, ...(process.env.AELAB_TEST_BROWSER ? { executablePath: process.env.AELAB_TEST_BROWSER } : {}) });
try {
  const context = await browser.newContext(), page = await context.newPage(), errors = [];
  context.on('page', page => page.on('pageerror', error => errors.push(error.message)));
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(origin + base + '/hosts/local/');
  await page.getByLabel('Administrator password').fill(process.env.AELAB_TEST_PASSWORD);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  const local = async () => (await (await context.request.get(origin + base + '/api/config')).json()).config.hosts[0];
  const form = page.getByRole('dialog', { name: 'Configure host', exact: true }), preview = form.getByRole('img', { name: 'Terminal preview' });
  const foreground = form.getByLabel('Terminal foreground', { exact: true }), font = form.getByLabel('Terminal font', { exact: true }), other = form.getByLabel('Font name', { exact: true });
  const type = async value => { await font.selectOption('Other…'); await other.fill(value); };
  const save = async () => { await form.getByRole('button', { name: 'Save', exact: true }).click(); await expect(form).toHaveCount(0); };
  const open = () => page.getByTitle('Edit host', { exact: true }).click();
  const terminal = async () => {
    const tty = await context.newPage(); await tty.goto(origin + base + '/hosts/local/tty/');
    await expect(tty.locator('.terminal-status')).toHaveAttribute('data-status', 'connected');
    const style = await tty.locator('.xterm-rows').evaluate(rows => { const { color, fontFamily } = getComputedStyle(rows); return { color, fontFamily }; });
    await tty.screenshot({ path: '/tmp/aelab-terminal-appearance.png' }); await tty.close(); return style;
  };

  await open(); await expect(foreground).toHaveValue('#d8e6df'); await expect(font).toHaveValue('');
  await save(); expect(await local()).not.toHaveProperty('foreground'); expect(await local()).not.toHaveProperty('font');
  const initial = await terminal(); expect(initial.color).toBe('rgb(216, 230, 223)'); expect(initial.fontFamily).toMatch(/^ui-monospace/);

  await open();
  const row = async label => (await form.getByLabel(label, { exact: true }).boundingBox()).y;
  expect(await row('Terminal background')).toBe(await row('Terminal foreground')); expect(await row('Host tint')).toBe(await row('Terminal background'));
  await foreground.fill('#ffcc66'); await expect(preview).toHaveCSS('color', 'rgb(255, 204, 102)');
  await type('No Such Font'); await expect(form.getByRole('status')).toContainText('Not found on this device');
  const available = (await font.locator('option').allInnerTexts()).slice(1, -1);
  expect(available).not.toContain('No Such Font'); expect(available.length).toBeGreaterThan(0);
  // Every font stays one choice away, whatever is selected now.
  for (const name of [...available].reverse()) { await font.selectOption(name); await expect(other).toHaveCount(0); await expect(form.getByRole('status')).toHaveCount(0); }
  await expect(font.locator('option')).toHaveCount(available.length + 2);
  const chosen = await font.inputValue();
  await page.screenshot({ path: '/tmp/aelab-host-appearance.png' }); await save();
  expect(await local()).toMatchObject({ foreground: '#ffcc66', font: chosen });
  const changed = await terminal(); expect(changed.color).toBe('rgb(255, 204, 102)'); expect(changed.fontFamily.replaceAll('"', '')).toMatch(new RegExp(`^${chosen}, ui-monospace`));

  await open(); await expect(font).toHaveValue(chosen); await type('Unlisted Mono'); await save();
  await open(); await expect(other).toHaveValue('Unlisted Mono'); await type('a"b'); await form.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(form.locator('.error')).toContainText('must be one font name');
  await form.getByRole('button', { name: 'Reset', exact: true }).click(); await expect(font).toHaveValue(''); await expect(foreground).toHaveValue('#d8e6df'); await save();
  expect(await local()).not.toHaveProperty('foreground'); expect(await local()).not.toHaveProperty('font');
  expect(errors).toEqual([]);
  console.log(`PASS: terminal foreground and font (${chosen}), preview, missing-font notice, validation and reset`);
} finally { await browser.close(); }
