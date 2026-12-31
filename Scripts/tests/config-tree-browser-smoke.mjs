// Configuration tree on a real isolated server; base-path-smoke.py owns server and cleanup.
import { chromium } from '../../Frontend/node_modules/playwright/index.mjs';
import { expect } from '../../Frontend/node_modules/@playwright/test/index.mjs';
const origin = process.env.AELAB_TEST_ORIGIN, base = '/lab/aelab';
const browser = await chromium.launch({ headless: true, ...(process.env.AELAB_TEST_BROWSER ? { executablePath: process.env.AELAB_TEST_BROWSER } : {}) });
try {
  const context = await browser.newContext(), page = await context.newPage(), errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(origin + base + '/');
  await page.getByLabel('Administrator password').fill(process.env.AELAB_TEST_PASSWORD);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  const source = async () => (await (await context.request.get(origin + base + '/api/config?format=source')).json());
  const opener = page.getByRole('button', { name: 'Configuration', exact: true });
  await expect(opener).toBeVisible();
  // Start from hand-written formatting that a plain re-serialization would destroy.
  const { revision } = await source(), csrf = (await (await context.request.get(origin + base + '/api/auth/session')).json()).csrf;
  const written = `{\n  "version" : 1,\n  "hosts": [\n    {"name": "Local", "transport": "local", "tools": ["shell"]},\n    {\n      "name": "Other",\n      "transport": "local",\n      "tint": "#112233"\n    }\n  ],\n  "tools": [\n    {"name": "Shell", "executable": "/bin/sh", "arguments": []},\n    {"name": "Second", "executable": "/bin/sh", "arguments": []}\n  ]\n}\n`;
  expect((await context.request.put(origin + base + '/api/config?format=source', { data: { content: written, revision }, headers: { Origin: origin, 'X-CSRF-Token': csrf } })).ok()).toBe(true);

  await page.reload(); await opener.click();
  const editor = page.getByRole('dialog', { name: 'Main configuration', exact: true }), tree = editor.getByRole('group', { name: 'Main configuration tree' });
  const button = name => editor.getByRole('button', { name, exact: true }), save = button('Save');
  await expect(tree).toBeVisible(); await expect(save).toBeDisabled(); await expect(button('Wrap lines')).toHaveCount(0);
  await expect(button('Remove version')).toHaveCount(0);
  await button('hosts › Other').click();
  const name = tree.getByRole('textbox', { name: 'hosts › Other › name', exact: true });
  await name.press('End'); await name.press('!');
  // The entry keeps its focus and place while its own label changes with every keystroke.
  const renamed = tree.getByRole('textbox', { name: 'hosts › Other! › name', exact: true });
  await expect(renamed).toBeFocused(); await renamed.press('Backspace'); await name.press('2');
  await tree.getByLabel('hosts › Other2 › tint color', { exact: true }).fill('#445566');
  await tree.getByLabel('Add field to hosts › Other2', { exact: true }).selectOption('tools');
  await button('Add tool to hosts › Other2 › tools').click();
  await tree.getByLabel('hosts › Other2 › tools › 1', { exact: true }).selectOption('second');
  await page.screenshot({ path: '/tmp/aelab-config-tree-dark.png' });
  await button('Validate').click(); await expect(editor.getByRole('status')).toContainText('Configuration valid');
  await save.click(); await expect(editor.getByRole('status')).toContainText('Saved');
  const expected = written.replace('"Other"', '"Other2"').replace('"tint": "#112233"', '"tint": "#445566",\n      "tools": ["second"]');
  expect((await source()).content).toBe(expected);

  // Expanded rows follow their entry, and moving back restores the exact text.
  await button('Move hosts › Other2 up').click();
  await expect(tree.getByLabel('hosts › Other2 › name', { exact: true })).toBeVisible(); await expect(button('hosts › Local')).toHaveAttribute('aria-expanded', 'false');
  await button('Move hosts › Other2 down').click(); await expect(save).toBeDisabled();

  await button('tools').click(); await button('Add tool to tools').click();
  await expect(tree.getByLabel('tools › 3 › name', { exact: true })).toBeFocused();
  await save.click(); await expect(editor.getByRole('alert')).toBeVisible(); expect((await source()).content).toBe(expected);
  await button('Remove tools › 3').click(); await expect(save).toBeDisabled();

  await button('Code').click(); const code = editor.getByLabel('Main configuration JSON');
  await expect(code).toHaveValue(expected); await code.fill('{ broken');
  await button('Tree').click(); await expect(tree.getByRole('alert')).toContainText('valid JSON');
  await button('Code').click(); await code.fill(expected); await button('Close').click(); await expect(editor).toHaveCount(0);
  await opener.click(); await expect(code).toHaveValue(expected); await button('Tree').click(); await button('Close').click();

  // In a quarter of a large screen every button stays in view, and only the document scrolls.
  await page.setViewportSize({ width: 960, height: 420 });
  await opener.click(); await button('hosts › Other2').click();
  for (const mode of ['Tree', 'Code']) {
    await button(mode).click();
    for (const name of ['Tree', 'Code', 'Validate', 'Save', 'Close']) await expect(button(name)).toBeInViewport({ ratio: 1 });
  }
  const left = async locator => (await locator.boundingBox()).x;
  expect(await left(button('Code'))).toBeLessThan(await left(editor.getByRole('heading')));
  expect(await left(editor.getByRole('heading'))).toBeLessThan(await left(button('Validate')));
  expect(await editor.evaluate(element => element.scrollHeight - element.clientHeight)).toBeLessThan(2);
  await button('Tree').click(); await button('Validate').click(); await expect(editor.getByRole('status')).toBeInViewport({ ratio: 1 });
  expect(await tree.evaluate(element => element.scrollHeight > element.clientHeight && element.clientHeight > 100)).toBe(true);
  await page.screenshot({ path: '/tmp/aelab-config-tree-short.png' }); await button('Close').click();
  await page.goto(origin + base + '/hosts/local/'); await page.getByTitle('Edit host', { exact: true }).click();
  const hostForm = page.getByRole('dialog', { name: 'Configure host', exact: true });
  await expect(hostForm.getByRole('button', { name: 'Save', exact: true })).toBeInViewport({ ratio: 1 });
  await page.screenshot({ path: '/tmp/aelab-host-form-short.png' });
  await hostForm.getByRole('button', { name: 'Cancel', exact: true }).click();

  await page.getByRole('button', { name: 'Toggle theme', exact: true }).click(); await page.setViewportSize({ width: 390, height: 844 });
  await opener.click(); await button('hosts › Other2').click(); await page.screenshot({ path: '/tmp/aelab-config-tree-mobile.png' });
  expect(await tree.evaluate(element => element.scrollWidth - element.clientWidth)).toBeLessThan(2);
  expect(errors).toEqual([]);
  console.log('PASS: tree edits, structure changes, preserved formatting, code switching and validation');
} finally { await browser.close(); }
