// Dashboard header controls on a real isolated server; base-path-smoke.py owns server and cleanup.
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
  const header = page.locator('.topbar'), tint = header.getByLabel('Host tint', { exact: true });
  const config = async () => (await (await context.request.get(origin + base + '/api/config')).json()).config;
  const accent = () => page.evaluate(() => document.documentElement.style.getPropertyValue('--accent'));
  const pick = (value, type) => tint.evaluate((element, [value, type]) => { element.value = value; element.dispatchEvent(new Event(type, { bubbles: true })); }, [value, type]);

  // Clicking the logo must reach the color input itself: that is what opens the native picker.
  await expect(tint).toBeEnabled();
  const logo = await header.locator('.tint-trigger svg').boundingBox();
  expect(await page.evaluate(([x, y]) => document.elementFromPoint(x, y).getAttribute('aria-label'), [logo.x + logo.width / 2, logo.y + logo.height / 2])).toBe('Host tint');
  await pick('#aa3366', 'input');
  await expect.poll(accent).toBe('#aa3366');
  expect((await config()).hosts.find(host => host.name === 'Local').tint).toBeUndefined();
  await pick('#aa3377', 'change');
  await expect.poll(async () => (await config()).hosts.find(host => host.name === 'Local').tint).toBe('#aa3377');
  await page.reload(); await expect.poll(accent).toBe('#aa3377');
  expect((await config()).hosts.find(host => host.name === 'Other').tint).toBeUndefined();

  // Name is aelab's own label; the machine's hostname is shown but cannot be edited.
  await expect(header.getByTitle('Edit host', { exact: true })).not.toHaveText(/loading|…/);
  const reported = await header.getByTitle('Edit host', { exact: true }).innerText();
  await header.getByTitle('Edit host', { exact: true }).click();
  const hostForm = page.getByRole('dialog', { name: 'Configure host', exact: true });
  await expect(hostForm.getByLabel('Name', { exact: true })).toHaveValue('Local');
  await expect(hostForm.locator('.reported-hostname')).toHaveText(reported);
  const formTitle = await hostForm.getByRole('heading').boundingBox(), hostname = await hostForm.locator('.reported-hostname').boundingBox();
  expect(hostname.x).toBeGreaterThan(formTitle.x + formTitle.width); expect(Math.abs(hostname.y + hostname.height / 2 - formTitle.y - formTitle.height / 2)).toBeLessThan(3);
  await page.screenshot({ path: '/tmp/aelab-host-form.png' });
  await hostForm.getByRole('button', { name: 'Cancel', exact: true }).click();

  const title = header.getByRole('button', { name: 'Screensaver', exact: true });
  await expect(title).toHaveText('aelab'); await title.click();
  const rain = page.getByRole('dialog', { name: 'Matrix rain screensaver', exact: true });
  await expect(rain).toBeVisible(); await expect(rain.locator('input')).toHaveCount(0);
  await page.keyboard.press('Escape'); await expect(rain).toHaveCount(0); await expect(title).toBeFocused();

  await header.getByRole('button', { name: 'Host launch menu', exact: true }).click();
  const menu = header.locator('.launch-options');
  await expect(menu.locator('small')).toHaveText(['Sessions']); await expect(menu.locator('hr')).toHaveCount(0);
  await expect(menu.getByRole('button').first()).toHaveText('Shell');
  await page.keyboard.press('Escape');

  const theme = header.getByRole('button', { name: 'Toggle theme', exact: true });
  for (const name of ['dark', 'light']) {
    await expect(page.locator('html')).toHaveAttribute('data-theme', name);
    const icon = await theme.locator('svg path').evaluateAll(paths => paths.map(path => { const style = getComputedStyle(path); return { stroke: style.stroke, fill: style.fill, text: getComputedStyle(path.closest('button')).color }; }));
    expect(icon).toHaveLength(2);
    expect(icon[0]).toMatchObject({ stroke: icon[0].text, fill: 'none' }); expect(icon[1].fill).toBe(icon[1].text);
    await page.screenshot({ path: `/tmp/aelab-header-${name}.png`, clip: { x: 0, y: 0, width: 1280, height: 220 } });
    await theme.click();
  }

  await page.getByRole('navigation').getByRole('button', { name: 'all', exact: true }).click();
  await expect(tint).toBeDisabled();
  expect(errors).toEqual([]);
  console.log('PASS: logo tint picker, title screensaver, Sessions menu and theme icon');
} finally { await browser.close(); }
