import type { PhoneOpen } from './types';

// Réponses simulées hors jeu (navigateur de développement, robot Playwright). Mémoire seulement, aucune requête réseau
// sauf, en développement, les textes Lua servis par le serveur Vite (vite.phone.config.ts, `/__phone_locale`).

type Json = Record<string, unknown>;
interface Msg { id: number; from: string; to: string; kind: string; body: string; ref: string | null; at: number; read: boolean }
interface Contact { id: number; name: string; phone: string; mail: string; addr: string; notes: string; grp: string; fav: boolean }

export const ME = '555-0142';
const now = () => Math.floor(Date.now() / 1000);
let seq = 500;
let msgs: Msg[] = [];
let contacts: Contact[] = [];
let blocked: string[] = [];
let calls: Array<{ id: number; peer: string; dir: string; at: number; secs: number }> = [];
let voicemails: Array<{ id: number; from: string; text: string; at: number }> = [];
let photos: Array<{ id: number; fav: boolean; taken: number; data: string }> = [];
let transfers: Array<{ id: number; peer: string; amount: number; dir: string; at: number }> = [];
let balance = 12500;
let settings = { wall: 'pop-1.webp', ring: 'ring-1.ogg', vol: 70, silent: false, dark: true };

const PHONE = /^\d{3}-\d{4}$/;

/** Image de démonstration (dégradé SVG en data URI). */
const SVG_NS = ['http:', '', 'www.w3.org', '2000', 'svg'].join('/');
function demo(a: string, b: string): string {
  const svg = `<svg xmlns='${SVG_NS}' width='300' height='400'><defs><linearGradient id='g' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='${a}'/><stop offset='1' stop-color='${b}'/></linearGradient></defs><rect width='300' height='400' fill='url(#g)'/></svg>`;
  return `data:image/svg+xml;base64,${btoa(svg)}`;
}

export function seedPhone(): void {
  const t = now();
  const C = (id: number, name: string, phone: string, notes = '', fav = false): Contact => ({ id, name, phone, mail: '', addr: '', notes, grp: '', fav });
  contacts = [C(1, 'Mia Lopez', '555-0187', 'Voisine', true), C(2, 'Sam Leroy', '555-0123', '', true), C(3, 'Noah Petit', '555-0166'), C(4, 'Jade Moreau', '555-0109'), C(5, 'Garage Del Perro', '555-0199', 'Ouvert de 8 h à 19 h')];
  const m = (from: string, to: string, body: string, at: number, read = true, kind = 'text', ref: string | null = null): Msg => ({ id: ++seq, from, to, kind, body, ref, at, read });
  msgs = [
    m('555-0187', ME, 'Tu passes ce soir ?', t - 7200),
    m(ME, '555-0187', 'Oui, vers 20 h.', t - 7000),
    m('555-0187', ME, 'Parfait, je te garde une place.', t - 6800),
    m('555-0187', ME, 'On se voit au parking du port ?', t - 300, false),
    m('555-0123', ME, 'Briefing à 18 h au poste.', t - 3600),
    m(ME, '555-0166', '', t - 90000, true, 'location', '441.0,-982.0'),
    m('Garage', ME, 'Ta voiture est prête. Tu peux passer la récupérer.', t - 1500, false, 'text', 'sys'),
    m('555-0109', ME, 'Merci pour hier !', t - 200000),
  ];
  blocked = [];
  calls = [
    { id: 1, peer: '555-0123', dir: 'missed', at: t - 3000, secs: 0 },
    { id: 2, peer: '555-0187', dir: 'out', at: t - 5000, secs: 142 },
    { id: 3, peer: '555-0166', dir: 'in', at: t - 90000, secs: 61 },
  ];
  voicemails = [{ id: 1, from: '555-0187', text: 'Rappelle-moi quand tu peux.', at: t - 90000 }];
  photos = [
    { id: 1, fav: true, taken: t - 4000, data: demo('#5d90ec', '#13254a') },
    { id: 2, fav: false, taken: t - 9000, data: demo('#e0a030', '#7a3b12') },
    { id: 3, fav: false, taken: t - 90000, data: demo('#2f7a66', '#0d1f1b') },
    { id: 4, fav: false, taken: t - 200000, data: demo('#d64545', '#3a1010') },
  ];
  transfers = [{ id: 1, peer: '555-0187', amount: 250, dir: 'out', at: t - 86400 }, { id: 2, peer: '555-0123', amount: 1200, dir: 'in', at: t - 172800 }];
  balance = 12500;
  settings = { wall: 'pop-1.webp', ring: 'ring-1.ogg', vol: 70, silent: false, dark: true };
}
seedPhone();

export const mockState = () => ({ msgs, contacts, photos, settings });

/** Données de `phone:open` simulées. */
export function mockOpen(over: Partial<PhoneOpen> = {}): PhoneOpen {
  const unread = msgs.filter((x) => x.to === ME && !x.read).length;
  return {
    number: ME,
    settings: { ...settings },
    apps: ['telephone', 'messages', 'contacts', 'camera', 'photos', 'reglages', 'banque', 'services'],
    badges: { messages: unread, telephone: 1 },
    recent: [
      { app: 'messages', title: 'Mia Lopez', body: 'On se voit au parking du port ?', at: now() - 300 },
      { app: 'telephone', title: 'Sam Leroy', body: 'Appel manqué', at: now() - 3000 },
    ],
    services: [{ id: 'police', color: '#2f6fd6', icon: 'shield' }, { id: 'ems', color: '#d64545', icon: 'cross' }, { id: 'mechanic', color: '#e0a030', icon: 'wrench' }],
    wallpapers: ['pop-1.webp', 'pop-2.webp', 'pop-3.webp', 'pop-4.webp'],
    ringtones: ['ring-1.ogg', 'ring-2.ogg', 'ring-3.ogg'],
    currency: '$',
    call: null,
    clock: { h: 21, m: 41, day: 20, month: 11, year: 2026, msPerMin: 2000 },
    lang: 'fr',
    rtl: false,
    accent: '#5d90ec',
    ...over,
  };
}

const peerOf = (x: Msg) => (x.from === ME ? x.to : x.from);

function relay(name: string, raw: unknown): unknown {
  const a = (typeof raw === 'object' && raw ? raw : {}) as Json;
  switch (name) {
    case 'settings:save': settings = { ...settings, ...(a as object) }; return { ok: true, settings };
    case 'messages:threads': {
      const last = new Map<string, Msg>();
      for (const x of msgs) last.set(peerOf(x), x);
      const items = [...last.entries()].sort((p, q) => q[1].at - p[1].at || q[1].id - p[1].id).map(([id, l]) => ({
        id, group: false, sys: !PHONE.test(id) || undefined, unread: msgs.filter((x) => x.from === id && x.to === ME && !x.read).length,
        last: { kind: l.kind, body: l.kind === 'text' ? l.body : l.kind === 'photo' ? 'Photo' : 'Position', me: l.from === ME, at: l.at, read: l.read },
      }));
      return { ok: true, items, pins: [], blocked, me: ME };
    }
    case 'messages:thread': {
      const p = String(a.phone);
      return { ok: true, items: msgs.filter((x) => peerOf(x) === p).map((x) => ({ ...x, me: x.from === ME, sys: x.ref === 'sys' || undefined })), more: false };
    }
    case 'messages:send': {
      const to = String(a.to);
      if (!PHONE.test(to)) return { ok: false, err: 'err_payload' };
      if (to === ME) return { ok: false, err: 'err_self' };
      if (to === '555-0000') return { ok: false, err: 'err_not_found' };
      const kind = String(a.kind ?? 'text');
      const msg: Msg = { id: ++seq, from: ME, to, kind, body: kind === 'text' ? String(a.body ?? '') : '', ref: kind === 'location' ? '441.0,-982.0' : a.ref == null ? null : String(a.ref), at: now(), read: false };
      if (kind === 'text' && !msg.body.trim()) return { ok: false, err: 'err_payload' };
      msgs = [...msgs, msg];
      return { ok: true, msg: { ...msg, me: true } };
    }
    case 'messages:read': { const p = String(a.phone); msgs = msgs.map((x) => (x.from === p && x.to === ME ? { ...x, read: true } : x)); return { ok: true }; }
    case 'messages:block': {
      const p = String(a.phone);
      blocked = blocked.filter((x) => x !== p);
      if (a.on === true) blocked = [...blocked, p];
      return { ok: true, blocked };
    }
    case 'messages:media': { const m = msgs.find((x) => x.id === raw); const ph = photos.find((p) => String(p.id) === m?.ref); return ph ? { ok: true, data: ph.data, kind: 'photo' } : { ok: false, err: 'err_not_found' }; }
    case 'phone:call': {
      const to = String(a.to);
      if (!PHONE.test(to)) return { ok: false, err: 'err_payload' };
      if (to === ME) return { ok: false, err: 'err_self' };
      if (to === '555-0000') return { ok: false, err: 'err_unreachable' };
      return { ok: true, callId: ++seq };
    }
    case 'phone:answer': return { ok: true, channel: 1000000 + Number(raw) };
    case 'phone:decline': case 'phone:hangup': return { ok: true };
    case 'phone:history': return { ok: true, items: calls };
    case 'phone:voicemail': return typeof a.text === 'string' && a.text ? { ok: true, id: ++seq } : { ok: false, err: 'err_payload' };
    case 'phone:voicemails': return { ok: true, items: voicemails };
    case 'contacts:list': return { ok: true, items: [...contacts].sort((x, y) => x.name.localeCompare(y.name)) };
    case 'contacts:save': {
      if (typeof a.name !== 'string' || !a.name.trim()) return { ok: false, err: 'err_payload' };
      const row: Contact = { id: typeof a.id === 'number' ? a.id : ++seq, name: a.name, phone: String(a.phone ?? ''), mail: '', addr: '', notes: String(a.notes ?? ''), grp: '', fav: a.fav === true };
      contacts = typeof a.id === 'number' ? contacts.map((c) => (c.id === a.id ? row : c)) : [...contacts, row];
      return { ok: true, id: row.id };
    }
    case 'contacts:delete': { const n = contacts.length; contacts = contacts.filter((c) => c.id !== raw); return contacts.length < n ? { ok: true } : { ok: false, err: 'err_not_found' }; }
    case 'photos:list': {
      const fav = a.scope === 'fav';
      const items = photos.filter((p) => !fav || p.fav).map((p) => ({ id: p.id, fav: p.fav, taken: p.taken, thumb: p.data }));
      return { ok: true, items, more: false, counts: { all: photos.length, fav: photos.filter((p) => p.fav).length, total: photos.length, trash: 0 } };
    }
    case 'photos:get': { const id = typeof raw === 'object' && raw ? (raw as Json).id : raw; const p = photos.find((x) => x.id === id); return p ? { ok: true, photo: { ...p, kind: 'photo', rating: 0, fx: 'none', albums: [], deleted: false } } : { ok: false, err: 'err_not_found' }; }
    case 'photos:delete': { photos = photos.filter((p) => p.id !== raw); return { ok: true, permanent: true, wallReset: false }; }
    case 'photos:favorite': { const id = typeof raw === 'object' && raw ? (raw as Json).id : raw; let fav = false; photos = photos.map((p) => (p.id === id ? ((fav = !p.fav), { ...p, fav }) : p)); return { ok: true, fav }; }
    case 'photos:thumb': return { ok: true };
    case 'photos:capture': return { ok: false, err: 'err_unavailable' };
    case 'photos:save': return { ok: false, err: 'err_payload' };
    case 'bank:get': return { ok: true, balance, items: transfers };
    case 'bank:transfer': {
      const amount = Number(a.amount);
      if (!Number.isInteger(amount) || amount < 1 || amount > 100000) return { ok: false, err: 'err_amount' };
      if (!PHONE.test(String(a.to))) return { ok: false, err: 'err_payload' };
      if (a.to === ME) return { ok: false, err: 'err_self' };
      if (amount > balance) return { ok: false, err: 'not_enough_money' };
      balance -= amount;
      const item = { id: ++seq, peer: String(a.to), amount, dir: 'out', at: now() };
      transfers = [item, ...transfers];
      return { ok: true, balance, item };
    }
    case 'services:call': return typeof a.id === 'string' ? { ok: true } : { ok: false, err: 'err_payload' };
    default: return { ok: false, err: 'err_unknown_call' };
  }
}

/** Textes Lua (développement : servis par Vite ; ailleurs : aucun, `t()` retombe sur les tables partagées puis la clé). */
async function luaLocale(lang: string): Promise<Record<string, unknown>> {
  if (!import.meta.env.DEV) return {};
  try {
    const r = await fetch(`/__phone_locale?lang=${encodeURIComponent(lang)}`);
    return r.ok ? ((await r.json()) as Record<string, unknown>) : {};
  } catch {
    return {};
  }
}

export async function simulate(name: string, data: unknown): Promise<unknown> {
  switch (name) {
    case 'phone:ready': {
      const lang = typeof location !== 'undefined' ? new URLSearchParams(location.search).get('lang') ?? 'fr' : 'fr';
      const locale = await luaLocale(lang);
      return { ok: true, locale, rtl: locale._rtl === true, accent: '#5d90ec', lang };
    }
    case 'phone:close': return { ok: true };
    case 'phone:relay': {
      const d = (data ?? {}) as { name?: string; data?: unknown };
      return relay(String(d.name), d.data);
    }
    case 'phone:camera': return { ok: false };
    case 'phone:waypoint': return { ok: true };
    default: return { ok: false };
  }
}
