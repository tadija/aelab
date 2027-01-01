// Project form tmux toggle on a real isolated server; base-path-smoke.py owns server and cleanup.
import { chromium } from '../../Frontend/node_modules/playwright/index.mjs';
import { expect } from '../../Frontend/node_modules/@playwright/test/index.mjs';
const origin = process.env.AELAB_TEST_ORIGIN, base = '/lab/aelab';
const browser = await chromium.launch({ headless: true, ...(process.env.AELAB_TEST_BROWSER ? { executablePath: process.env.AELAB_TEST_BROWSER } : {}) });
try {
  const context = await browser.newContext(), page = await context.newPage(), errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(origin + base + '/hosts/local/');
  await page.getByLabel('Administrator password').fill(process.env.AELAB_TEST_PASSWORD);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  const projects = async () => (await (await context.request.get(origin + base + '/api/config')).json()).config.hosts[0].projects;
  const form = page.getByRole('dialog', { name: 'Configure project', exact: true });
  const directory = form.getByLabel('Absolute project directory', { exact: true }), tmux = form.getByRole('button', { name: 'tmux', exact: true });
  const save = async () => { await form.getByRole('button', { name: 'Save', exact: true }).click(); await expect(form).toHaveCount(0); };
  const edit = name => page.getByRole('region', { name: 'PROJECTS', exact: true }).locator('li').filter({ hasText: name }).getByRole('button', { name: 'Edit', exact: true }).click();
  const color = locator => locator.evaluate(element => getComputedStyle(element).borderTopColor);

  await expect(page.getByRole('link', { name: 'Work', exact: true })).toBeVisible();
  const root = (await projects())[0].dir;
  await page.getByRole('button', { name: 'Add project', exact: true }).click();
  await expect(tmux).toHaveAttribute('aria-pressed', 'false'); await directory.fill(root + '/My Site.example');
  await tmux.focus(); const plain = await color(directory);
  await tmux.click(); await expect(tmux).toHaveAttribute('aria-pressed', 'true');
  await expect.poll(() => color(directory)).not.toBe(plain); expect(await color(directory)).toBe(await color(tmux));
  await page.screenshot({ path: '/tmp/aelab-project-form.png' }); await save();
  expect((await projects())[1]).toMatchObject({ name: 'My Site.example', session: 'my-site-example' });

  // Renaming the project keeps its running session.
  await edit('My Site.example'); await expect(tmux).toHaveAttribute('aria-pressed', 'true');
  const name = form.getByLabel('Name', { exact: true });
  if (await name.getAttribute('readonly') !== null) await form.getByRole('button', { name: 'Custom name' }).click();
  await name.fill('Renamed'); await save();
  expect((await projects())[1]).toMatchObject({ name: 'Renamed', session: 'my-site-example' });
  await edit('Renamed'); await tmux.click(); await save(); expect((await projects())[1]).not.toHaveProperty('session');
  await edit('Work'); await expect(tmux).toHaveAttribute('aria-pressed', 'false'); await save(); expect((await projects())[0]).not.toHaveProperty('session');
  // The fixture's extra key stands for a setting from a newer version.
  expect((await projects())[0]).toMatchObject({ name: 'Work', fromNewerVersion: { kept: true } });
  expect(errors).toEqual([]);
  console.log('PASS: project tmux toggle, derived and kept session names, and turning it off');
} finally { await browser.close(); }
