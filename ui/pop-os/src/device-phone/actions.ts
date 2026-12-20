import { fetchPhone, phoneNui } from './nui';
import { playOnce, startRing, stopRing } from './sounds';
import { DEFAULT_SETTINGS, phone, type Banner } from './store';
import type { CallState, PhoneOpen, PhoneSettings, PushAlert, PushCall, PushMessage, ReadyReply } from './types';

// Actions du téléphone : messages du client Lua, navigation, réglages. Les applis partagées reçoivent les events DOM
// attendus (`pop-message`, `pop-call`) et demandent l'ouverture d'une autre appli par `pop-open-app`.

let bannerTimer: ReturnType<typeof setTimeout> | null = null;
let bannerSeq = 0;

function clearBannerTimer(): void {
  if (bannerTimer) clearTimeout(bannerTimer);
  bannerTimer = null;
}

export function showBanner(b: Omit<Banner, 'key'>): void {
  clearBannerTimer();
  phone.set({ banner: { ...b, key: ++bannerSeq } });
  bannerTimer = setTimeout(() => { bannerTimer = null; phone.set({ banner: null }); }, b.kind === 'alert' ? 8000 : 4000);
}

export function hideBanner(): void {
  clearBannerTimer();
  phone.set({ banner: null });
}

export function openApp(app: string, data?: unknown): void {
  const s = phone.get();
  if (!s.boot || !s.boot.apps.includes(app)) return;
  const badges = { ...s.badges };
  delete badges[app]; // la liste de l'appli montre elle-même ses non-lus
  phone.set({ screen: 'app', app, appData: data, appKey: s.appKey + 1, badges });
}

export function goHome(): void {
  phone.set({ screen: 'home', app: null, appData: undefined });
}

export function unlock(): void {
  if (phone.get().screen === 'locked') phone.set({ screen: 'home' });
}

export async function requestClose(): Promise<void> {
  await fetchPhone('phone:close', {});
  closeLocal();
}

/** Fermeture côté page : l'écran est démonté (aucune minuterie), seule la pastille d'appel peut rester. */
export function closeLocal(): void {
  hideBanner();
  phone.set({ open: false, screen: 'locked', app: null, appData: undefined });
}

/** Applique un réglage tout de suite, puis le fait enregistrer par le serveur (valeur du serveur gardée au retour). */
export async function saveSettings(patch: Partial<PhoneSettings>): Promise<{ ok: boolean; err?: string }> {
  const before = phone.get().settings;
  phone.set({ settings: { ...before, ...patch } });
  const r = await phoneNui.call<{ ok: boolean; err?: string; settings?: PhoneSettings }>('settings:save', patch);
  if (r.ok && r.settings) phone.set({ settings: { ...DEFAULT_SETTINGS, ...r.settings } });
  else if (!r.ok) phone.set({ settings: before });
  return { ok: r.ok, err: r.err };
}

function onOpen(d: PhoneOpen): void {
  const settings = { ...DEFAULT_SETTINGS, ...(d.settings ?? {}) };
  const call = d.call && d.call.state !== 'end' ? d.call : phone.get().call;
  phone.set({
    open: true, boot: d, settings, lang: d.lang ?? phone.get().lang, rtl: d.rtl ?? phone.get().rtl, accent: d.accent ?? phone.get().accent,
    badges: { ...(d.badges ?? {}) }, notifs: [...(d.recent ?? [])], banner: null, clock: d.clock, clockAt: Date.now(),
    screen: 'locked', app: null, appData: undefined, call: call ?? null,
  });
  // Appel qui sonne : directement l'appli Téléphone, sans écran verrouillé. Appel en cours : on y revient aussi.
  if (d.ring) openApp('telephone', { ring: { id: d.ring.id, from: d.ring.from } });
  else if (call && call.state !== 'end') openApp('telephone', { call });
}

function onMessage(m: PushMessage): void {
  const s = phone.get();
  if (m.silent !== true) playOnce('sms.ogg', m.vol ?? s.settings.vol);
  window.dispatchEvent(new CustomEvent('pop-message', { detail: m }));
  if (!s.open) return;
  const inThread = s.screen === 'app' && s.app === 'messages';
  if (!inThread) phone.set({ badges: { ...s.badges, messages: (s.badges.messages ?? 0) + 1 } });
  const title = m.name || m.from;
  if (s.screen === 'locked') phone.set({ notifs: [{ app: 'messages', title, body: m.body, at: m.at }, ...s.notifs].slice(0, 5) });
  else if (!inThread) showBanner({ kind: 'message', app: 'messages', title, body: m.body, from: m.sys ? undefined : m.from });
}

function onCall(c: PushCall): void {
  const s = phone.get();
  const cur: CallState = { id: c.id, state: c.state, from: c.from, name: c.name, out: c.out, why: c.why };
  if (c.state === 'ring') {
    if (!c.out && c.silent !== true && !s.settings.silent) startRing(c.ringFile ?? s.settings.ring, c.vol ?? s.settings.vol);
    phone.set({ call: cur });
  } else if (c.state === 'active') {
    stopRing();
    phone.set({ call: cur, callSince: Date.now() });
  } else {
    stopRing();
    const after: Partial<typeof s> = { call: null, callSince: 0 };
    if (c.why === 'missed' && !c.out && s.open) {
      after.badges = { ...s.badges, telephone: (s.badges.telephone ?? 0) + 1 };
    }
    phone.set(after);
  }
  window.dispatchEvent(new CustomEvent('pop-call', { detail: { ...cur } }));
  if (s.open && c.state === 'ring' && !c.out && !(s.screen === 'app' && s.app === 'telephone')) {
    openApp('telephone', { ring: { id: c.id, from: c.from } });
  }
}

function onAlert(a: PushAlert): void {
  if (!phone.get().open) return;
  showBanner({ kind: 'alert', app: 'services', title: a.service, body: a.text || a.from, from: a.from, x: a.x, y: a.y });
}

/** Messages `phone:*` du client Lua. */
export function handleMessage(action: string, data: unknown): void {
  const d = (data ?? {}) as Record<string, unknown>;
  switch (action) {
    case 'open': onOpen(d as unknown as PhoneOpen); break;
    case 'close': closeLocal(); break;
    case 'message': onMessage(d as unknown as PushMessage); break;
    case 'read': window.dispatchEvent(new CustomEvent('pop-message', { detail: { read: d.by } })); break;
    case 'call': onCall(d as unknown as PushCall); break;
    case 'alert': onAlert(d as unknown as PushAlert); break;
    default: break;
  }
}

/** Réponse de `phone:ready` : textes Lua, sens, accent. */
export function applyReady(r: ReadyReply | null): void {
  if (!r || !r.ok) return;
  const patch: Partial<ReturnType<typeof phone.get>> = {};
  if (r.locale && typeof r.locale === 'object') patch.locale = r.locale;
  if (typeof r.rtl === 'boolean') patch.rtl = r.rtl;
  if (typeof r.accent === 'string') patch.accent = r.accent;
  if (typeof r.lang === 'string') patch.lang = r.lang;
  phone.set(patch);
}
