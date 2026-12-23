import { Resources } from './resources';

/** Polling and activity renewal have one owner and consult current reactive state. */
export function dashboardLifecycle(options: {
  active: () => boolean;
  dashboard: () => boolean;
  clock: () => void;
  refresh: () => void;
  pins: () => void;
  configuration: () => void;
  renew: () => Promise<unknown>;
}, target: EventTarget = window, visibility: EventTarget = document) {
  const resources = new Resources();
  let lastRenewal = Date.now();
  const pins = () => { if (options.active() && options.dashboard()) options.pins(); };
  resources.interval(() => { options.clock(); if (options.active() && options.dashboard()) options.refresh(); }, 15000);
  resources.interval(pins, 2000);
  resources.interval(() => { if (options.active() && options.dashboard()) options.configuration(); }, 30000);
  const renew = () => {
    if (!options.active() || Date.now() - lastRenewal < 3600000) return;
    lastRenewal = Date.now();
    void options.renew().catch(() => { lastRenewal = 0; });
  };
  for (const event of ['focus', 'pointerdown', 'keydown', 'wheel']) resources.listen(target, event, renew, { passive: true, capture: true });
  resources.listen(target, 'focus', pins);
  resources.listen(visibility, 'visibilitychange', pins);
  return () => resources.dispose();
}
