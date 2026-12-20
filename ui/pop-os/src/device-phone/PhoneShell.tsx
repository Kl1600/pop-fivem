import { Component, Suspense, lazy, useCallback, useEffect, useMemo, useState, type ComponentType, type ErrorInfo, type ReactNode } from 'react';
import {
  ClockContext, DarkContext, LayoutContext, NotifyContext, NuiContext, SettingsContext, TContext, palette, safeAccent,
  type AppProps, type SettingsApi, type TFn,
} from '../kit';
import { applyReady, goHome, handleMessage, hideBanner, openApp, requestClose, saveSettings, unlock } from './actions';
import { Banner } from './Banner';
import { CallPill } from './CallPill';
import { capsFor } from './caps';
import { gameTime, hhmm, longDate } from './clock';
import { Home } from './Home';
import { loadTable, makePhoneT, tableOf } from './i18n';
import { LockScreen } from './LockScreen';
import { assetUrl, fetchPhone, onPhoneMessage, phoneNui } from './nui';
import { phoneApp } from './registry';
import { phone, usePhone } from './store';
import { StatusBar } from './StatusBar';
import type { PhoneSettings, ReadyReply } from './types';
import './phone.css';

// Dimensions de référence du téléphone (mises à l'échelle) : coque 410 x 888, écran 390 x 868 (ratio 9/19,5).
export const FRAME_W = 410;
export const FRAME_H = 888;

/** Table d'interface de la langue : chargée à la demande (l'anglais sert en attendant). */
function useTable(lang: string) {
  const [table, setTable] = useState(() => tableOf(lang));
  useEffect(() => {
    let live = true;
    if (tableOf(lang)) setTable(tableOf(lang));
    else void loadTable(lang).then((t) => { if (live) setTable(t); });
    return () => { live = false; };
  }, [lang]);
  return table;
}

/** Hauteur affichée : min(78vh, 860px). */
function useScale(): number {
  const calc = () => Math.min(window.innerHeight * 0.78, 860) / FRAME_H;
  const [k, setK] = useState(calc);
  useEffect(() => {
    const on = () => setK(calc());
    window.addEventListener('resize', on);
    return () => window.removeEventListener('resize', on);
  }, []);
  return k;
}

/** Heure du jeu, recalculée à chaque minute du jeu (minuterie active seulement téléphone ouvert). */
function useGameClock(): { h: number; m: number; date: Date } {
  const snap = usePhone((s) => s.clock);
  const at = usePhone((s) => s.clockAt);
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    if (!snap) return;
    let id: ReturnType<typeof setTimeout>;
    const loop = () => {
      const g = gameTime(snap, at, Date.now());
      id = setTimeout(() => { setNow(Date.now()); loop(); }, g.nextIn);
    };
    loop();
    return () => clearTimeout(id);
  }, [snap, at]);
  if (!snap) { const d = new Date(now); return { h: d.getHours(), m: d.getMinutes(), date: d }; }
  return gameTime(snap, at, now);
}

class AppBoundary extends Component<{ children: ReactNode; fallback: ReactNode; id: string }, { failed: boolean }> {
  state = { failed: false };
  static getDerivedStateFromError(): { failed: boolean } { return { failed: true }; }
  componentDidCatch(error: unknown, info: ErrorInfo): void { console.error(`[pop_phone] ${this.props.id}:`, error, info.componentStack); }
  render(): ReactNode { return this.state.failed ? this.props.fallback : this.props.children; }
}

const loaded = new Map<string, ComponentType<AppProps>>();
function appComponent(id: string): ComponentType<AppProps> | null {
  const m = phoneApp(id);
  if (!m) return null;
  let C = loaded.get(id);
  if (!C) {
    C = lazy(m.load);
    loaded.set(id, C);
  }
  return C;
}

/** Fond d'écran : fichier de la ressource, ou photo de la galerie (`photo:<id>`, lue une fois). */
function useWallpaper(wall: string): string {
  const [photo, setPhoto] = useState<{ id: string; data: string } | null>(null);
  const pid = /^photo:(\d+)$/.exec(wall)?.[1];
  useEffect(() => {
    if (!pid || photo?.id === pid) return;
    let live = true;
    void phoneNui.call<{ ok: boolean; photo?: { data: string } }>('photos:get', Number(pid)).then((r) => {
      if (live && r.ok && r.photo) setPhoto({ id: pid, data: r.photo.data });
    });
    return () => { live = false; };
  }, [pid, photo]);
  if (pid) return photo?.id === pid ? `url("${photo.data}")` : 'linear-gradient(160deg,#13254a,#060a14)';
  return `url("${assetUrl('wallpapers', wall)}")`;
}

function Screen({ t }: { t: TFn }) {
  const screen = usePhone((s) => s.screen);
  const app = usePhone((s) => s.app);
  const appData = usePhone((s) => s.appData);
  const appKey = usePhone((s) => s.appKey);
  const boot = usePhone((s) => s.boot);
  const settings = usePhone((s) => s.settings);
  const badges = usePhone((s) => s.badges);
  const notifs = usePhone((s) => s.notifs);
  const banner = usePhone((s) => s.banner);
  const lang = usePhone((s) => s.lang);
  const dark = settings.dark;
  const time = useGameClock();
  const wall = useWallpaper(settings.wall);
  const apps = useMemo(() => boot?.apps ?? [], [boot]);
  const c = palette(dark);

  // Échap ferme, Entrée déverrouille. Écouteur présent seulement téléphone ouvert.
  useEffect(() => {
    const h = (e: KeyboardEvent) => {
      if (e.key === 'Escape') void requestClose();
      else if (e.key === 'Enter' && phone.get().screen === 'locked') unlock();
    };
    window.addEventListener('keydown', h);
    return () => window.removeEventListener('keydown', h);
  }, []);
  // Une appli demande l'ouverture d'une autre (Contacts -> Messages, Messages -> Téléphone).
  useEffect(() => {
    const h = (e: Event) => {
      const d = (e as CustomEvent).detail as { app?: string; data?: unknown } | null;
      if (d && typeof d.app === 'string') openApp(d.app === 'reglages-tel' ? 'reglages' : d.app, d.data);
    };
    window.addEventListener('pop-open-app', h);
    return () => window.removeEventListener('pop-open-app', h);
  }, []);
  // Réglages enregistrés par l'appli Réglages (fond, sonnerie, sombre) : l'appareil suit.
  useEffect(() => {
    const h = (e: Event) => {
      const d = (e as CustomEvent).detail as Partial<PhoneSettings> | null;
      if (d && typeof d === 'object') phone.set({ settings: { ...phone.get().settings, ...d } });
    };
    window.addEventListener('pop-phone-settings', h);
    return () => window.removeEventListener('pop-phone-settings', h);
  }, []);

  const App = app ? appComponent(app) : null;
  const inApp = screen === 'app' && App !== null;
  const caps = app ? capsFor(app, apps) : undefined;
  const data = app === 'reglages' || app === 'banque' || app === 'services'
    ? { ...(typeof appData === 'object' && appData ? appData : {}), number: boot?.number, settings, wallpapers: boot?.wallpapers ?? [], ringtones: boot?.ringtones ?? [], currency: boot?.currency ?? '$', services: boot?.services ?? [] }
    : appData;
  const fallback = (
    <div role="alert" style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 16, background: c.bg, color: c.fg }}>
      <span style={{ fontSize: 20, fontWeight: 700 }}>{t('app.crashed')}</span>
      <button type="button" onClick={goHome} style={{ padding: '10px 26px', borderRadius: 14, background: 'var(--accent)', color: '#fff', fontWeight: 600 }}>{t('app.back_home')}</button>
    </div>
  );
  const statusLight = inApp && !dark && app !== 'camera';

  return (
    <div className={`pp-screen ${dark ? '' : 'light'}`} data-screen={screen} data-app={app ?? undefined}>
      {!inApp && <div className="pp-wall" style={{ backgroundImage: wall }} />}
      {screen === 'home' && <div className="pp-layer" style={{ background: 'rgba(0,0,0,.12)' }} />}
      {screen === 'locked' && (
        <LockScreen time={hhmm(time.h, time.m)} date={longDate(time.date, lang)} notifs={notifs} onUnlock={unlock} />
      )}
      {screen === 'home' && <Home apps={apps} badges={badges} onOpen={(id) => openApp(id)} />}
      {inApp && App && (
        <div className="pp-app" data-layer="app" style={{ background: app === 'camera' ? '#000' : c.bg, color: c.fg }}>
          <AppBoundary key={appKey} id={app!} fallback={fallback}>
            <Suspense fallback={null}>
              <App id={app!} layout="compact" dark={dark} t={t} nui={phoneNui} close={goHome} data={data} caps={caps} />
            </Suspense>
          </AppBoundary>
        </div>
      )}
      <StatusBar h={time.h} m={time.m} silent={settings.silent} showTime={screen !== 'locked'} light={statusLight} />
      {banner && (
        <Banner b={banner} blur={screen !== 'home'} onClose={hideBanner}
          onOpen={() => { hideBanner(); unlock(); openApp(banner.app, banner.from ? { to: banner.from } : undefined); }}
          onGps={() => { void phoneNui.post('waypoint', { x: banner.x, y: banner.y }); hideBanner(); }} />
      )}
      {screen !== 'locked' && (
        <div className="pp-gesture" role="button" aria-label={t('app.back_home')} data-gesture="1" onClick={goHome} style={{ color: inApp && !dark ? '#000' : '#fff' }}>
          <span />
        </div>
      )}
      <span className="pp-cam" aria-hidden="true" />
    </div>
  );
}

/** Téléphone ouvert : fournisseurs du kit, cadre et écran. */
export function Phone() {
  const lang = usePhone((s) => s.lang);
  const rtl = usePhone((s) => s.rtl);
  const locale = usePhone((s) => s.locale);
  const accent = usePhone((s) => s.accent);
  const settings = usePhone((s) => s.settings);
  const boot = usePhone((s) => s.boot);
  const k = useScale();
  const table = useTable(lang);
  const t = useMemo(() => makePhoneT(lang, locale, table), [lang, locale, table]);
  const dark = settings.dark;

  const settingsApi: SettingsApi = useMemo(() => ({
    settings: { lang, dark, vol: settings.vol, wall: settings.wall, glass: 100, blur: false },
    name: t('os_name'), serial: '', battery: 100, lang,
    set: (patch) => { if (typeof patch.wall === 'string') void saveSettings({ wall: patch.wall }); if (typeof patch.dark === 'boolean') void saveSettings({ dark: patch.dark }); },
    setLang: () => {},
    changeCode: async () => ({ ok: false, err: 'err_unavailable' }),
    apps: boot?.apps ?? [],
    install: async () => ({ ok: false, err: 'err_unavailable' }),
    uninstall: async () => ({ ok: false, err: 'err_unavailable' }),
    rename: async () => ({ ok: false, err: 'err_unavailable' }),
    info: { phone: boot?.number ?? '', model: '', os: t('os_name'), created: 0, lastOpen: 0 },
  }), [lang, dark, settings.vol, settings.wall, boot, t]);
  const clockApi = useMemo(() => ({ gameMs: () => Date.now(), setSchedule: () => {} }), []);
  const notify = useCallback(() => {}, []);

  useEffect(() => {
    document.documentElement.dir = rtl ? 'rtl' : 'ltr';
    document.documentElement.lang = lang;
  }, [rtl, lang]);

  const a = safeAccent(accent) ?? '#5d90ec';
  const h = FRAME_H * k;
  const w = FRAME_W * k;
  return (
    <TContext.Provider value={t}>
        <LayoutContext.Provider value="compact">
          <DarkContext.Provider value={dark}>
            <NuiContext.Provider value={phoneNui}><ClockContext.Provider value={clockApi}>
              <NotifyContext.Provider value={notify}><SettingsContext.Provider value={settingsApi}>
                <div className={`pp-root pop ${dark ? 'dk' : ''}`} dir={rtl ? 'rtl' : 'ltr'} data-phone="1" data-blur="off" data-theme={dark ? 'dark' : 'light'}
                  style={{ ['--accent' as string]: a, ['--ga' as string]: '0.72', ['--gad' as string]: '0.73' } as React.CSSProperties}>
                  <div className="pp-slot pp-in" style={{ width: w, height: h }}>
                    <div className="pp-frame" style={{ transform: `scale(${k})` }}>
                      <Screen t={t} />
                    </div>
                  </div>
                </div>
              </SettingsContext.Provider></NotifyContext.Provider>
            </ClockContext.Provider></NuiContext.Provider>
          </DarkContext.Provider>
        </LayoutContext.Provider>
    </TContext.Provider>
  );
}

/** Pastille d'appel, téléphone fermé. */
function ClosedPill() {
  const call = usePhone((s) => s.call);
  const since = usePhone((s) => s.callSince);
  const lang = usePhone((s) => s.lang);
  const locale = usePhone((s) => s.locale);
  const rtl = usePhone((s) => s.rtl);
  const table = useTable(lang);
  const t = useMemo(() => makePhoneT(lang, locale, table), [lang, locale, table]);
  if (!call || call.state === 'end') return null;
  return (
    <TContext.Provider value={t}>
      <div className="pp-root" dir={rtl ? 'rtl' : 'ltr'}><CallPill call={call} since={since} /></div>
    </TContext.Provider>
  );
}

/** Écoute permanente des messages du client : seul élément actif téléphone fermé (un écouteur, aucune minuterie). */
export function PhoneHost() {
  const open = usePhone((s) => s.open);
  useEffect(() => {
    const off = onPhoneMessage(handleMessage);
    void fetchPhone<ReadyReply>('phone:ready', {}).then(applyReady);
    return off;
  }, []);
  return open ? <Phone /> : <ClosedPill />;
}
