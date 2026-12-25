// Real isolated dashboard/tool launches; base-path-smoke.py owns server and cleanup.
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
  await expect(page.getByRole('link', { name: 'Work', exact: true })).toBeVisible();
  const csrf = (await (await context.request.get(origin + base + '/api/auth/session')).json()).csrf;
  const snapshot = await (await context.request.get(origin + base + '/api/config')).json();
  const directory = snapshot.config.hosts.find(host => host.name === 'Local').projects[0].dir;
  const script = 'export LAUNCH_ARGS="$*"; printf "ARGS:%s\\n" "$LAUNCH_ARGS"; exec /bin/sh';
  snapshot.config.tools = [
    { name: 'Launch probe', executable: '/bin/sh', directory, arguments: ['-c', script, 'aelab', 'normal'], altArguments: ['-c', script, 'aelab', 'alternate'], yoloArguments: ['yolo'] },
    { name: 'Normal only', executable: '/bin/sh', directory, arguments: ['-c', script, 'aelab', 'normal-only'] },
  ];
  snapshot.config.hosts.find(host => host.name === 'Local').tools = ['launch-probe', 'normal-only'];
  expect((await context.request.put(origin + base + '/api/config', { data: snapshot, headers: { Origin: origin, 'X-CSRF-Token': csrf } })).ok()).toBe(true);
  await page.reload();
  const toggle = page.getByRole('button', { name: 'YOLO mode', exact: true });
  const tool = page.getByRole('region', { name: 'TOOLS', exact: true }).getByRole('link', { name: 'Launch probe', exact: true });
  const normalOnly = page.getByRole('region', { name: 'TOOLS', exact: true }).getByRole('link', { name: 'Normal only', exact: true });
  const projectTool = page.getByRole('button', { name: 'Open Launch probe in Work', exact: true });
  await expect(toggle).toHaveAttribute('aria-pressed', 'false');
  expect(await page.locator('.topbar > .host-launch button').evaluateAll(buttons => buttons.slice(-2).map(button => button.getAttribute('aria-label')))).toEqual(['Host launch menu', 'YOLO mode']);
  expect(await page.locator('.topbar > .actions button').first().getAttribute('aria-label')).toBe('Toggle theme');
  await expect(page.getByRole('button', { name: 'YOLO', exact: true })).toHaveCount(0);
  await expect(normalOnly).toHaveAttribute('aria-disabled', 'false');

  async function launch(control, marker, yolo) {
    const opened = context.waitForEvent('page');
    await control.click();
    const terminal = await opened;
    await expect(terminal.locator('.terminal-status')).toHaveAttribute('data-status', 'connected');
    await expect(terminal.locator('.xterm-rows')).toContainText(marker);
    await expect(terminal).toHaveURL(/\/tty\/pinned\//);
    expect(new URL(terminal.url()).searchParams.get('yolo') === '1').toBe(yolo);
    return terminal;
  }
  const normalStyle = await projectTool.evaluate(el => ({
    borderColor: getComputedStyle(el).borderTopColor,
    borderStyle: getComputedStyle(el).borderTopStyle,
    dot: getComputedStyle(el, '::before').content,
  }));
  expect(normalStyle.borderStyle).toBe('solid');
  expect(normalStyle.dot).toBe('none');
  const running = await launch(tool, 'ARGS:normal', false);
  const runningURL = running.url();
  await toggle.click();
  await expect(toggle).toHaveAttribute('aria-pressed', 'true');
  const yoloStyle = await projectTool.evaluate(el => ({
    borderColor: getComputedStyle(el).borderTopColor,
    borderStyle: getComputedStyle(el).borderTopStyle,
    dot: getComputedStyle(el, '::before').content,
  }));
  expect(yoloStyle.borderStyle).toBe('dashed');
  expect(yoloStyle.borderColor).not.toBe(normalStyle.borderColor);
  expect(yoloStyle.dot).not.toBe('none');
  await page.getByRole('button', { name: 'Other', exact: true }).click();
  await expect(toggle).toHaveAttribute('aria-pressed', 'true');
  await page.getByRole('button', { name: 'Local', exact: true }).click();
  await expect(normalOnly).toHaveAttribute('aria-disabled', 'true');
  await expect(page.getByRole('button', { name: 'Open Normal only in Work', exact: true })).toHaveCount(0);
  const standalone = await launch(tool, 'ARGS:normal yolo', true);
  const project = await launch(projectTool, 'ARGS:normal yolo', true);
  await project.close(); await standalone.close();

  // Changing the dashboard toggle leaves the same existing shell and arguments.
  await expect(running.locator('.terminal-status')).toHaveAttribute('data-status', 'connected');
  expect(running.url()).toBe(runningURL);
  await running.locator('.xterm-helper-textarea').pressSequentially('printf "STILL:%s\\n" "$LAUNCH_ARGS"');
  await running.locator('.xterm-helper-textarea').press('Enter');
  await expect(running.locator('.xterm-rows > div').filter({ hasText: /^STILL:normal\s*$/ }).last()).toBeVisible();
  await running.close();

  // Host-menu tools use the same state; ALT still combines with YOLO.
  await page.getByRole('button', { name: 'Host launch menu', exact: true }).click();
  const menu = await launch(page.locator('.launch-options').getByRole('button', { name: 'Launch probe', exact: true }), 'ARGS:normal yolo', true);
  await menu.close();
  const altOpened = context.waitForEvent('page');
  await projectTool.click({ modifiers: ['Alt'] });
  const alternate = await altOpened;
  await expect(alternate.locator('.xterm-rows')).toContainText('ARGS:alternate yolo');
  await alternate.close();

  await toggle.click();
  const resetStyle = await projectTool.evaluate(el => ({
    borderColor: getComputedStyle(el).borderTopColor,
    borderStyle: getComputedStyle(el).borderTopStyle,
    dot: getComputedStyle(el, '::before').content,
  }));
  expect(resetStyle).toEqual(normalStyle);
  await expect(normalOnly).toHaveAttribute('aria-disabled', 'false');
  await expect(page.getByRole('button', { name: 'Open Normal only in Work', exact: true })).toBeVisible();
  const normalProject = await launch(projectTool, 'ARGS:normal', false);
  await normalProject.close();
  expect(errors).toEqual([]);
  console.log('PASS: one header YOLO toggle after host + button; project/tool/menu arguments, unsupported tools, ALT and running-session isolation');
} finally { await browser.close(); }
