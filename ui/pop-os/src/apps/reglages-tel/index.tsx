import { useEffect, useRef, useState } from 'react';
import { Avatar, CompactHeader, Group, Row, Slider, Switch, Toast, openOtherApp, palette, type AppProps, type NuiResult } from '../../kit';

// Réglages du téléphone : fond d'écran, sonnerie et volume, silencieux, sombre, numéros bloqués, mon numéro.
// Chaque changement est enregistré par `settings:save` ; l'appareil suit par l'event `pop-phone-settings`.

interface PhoneSettings { wall: string; ring: string; vol: number; silent: boolean; dark: boolean }
interface Data { number?: string; settings?: PhoneSettings; wallpapers?: string[]; ringtones?: string[] }
interface SaveRes extends NuiResult { settings?: PhoneSettings }

const file = (dir: string, f: string) => `../${dir}/${encodeURIComponent(f)}`;

export default function App({ t, dark, nui, data }: AppProps) {
  const c = palette(dark);
  const d = (data ?? {}) as Data;
  const [s, setS] = useState<PhoneSettings>(d.settings ?? { wall: '', ring: '', vol: 70, silent: false, dark: true });
  const [page, setPage] = useState<'main' | 'blocked'>('main');
  const [blocked, setBlocked] = useState<string[] | null>(null);
  const [toast, setToast] = useState('');
  const audio = useRef<HTMLAudioElement | null>(null);
  const volTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const walls = d.wallpapers ?? [];
  const rings = d.ringtones ?? [];

  useEffect(() => () => {
    audio.current?.pause();
    if (volTimer.current) clearTimeout(volTimer.current);
  }, []);

  const save = async (patch: Partial<PhoneSettings>) => {
    const before = s;
    const next = { ...s, ...patch };
    setS(next);
    window.dispatchEvent(new CustomEvent('pop-phone-settings', { detail: patch }));
    const r = await nui.call<SaveRes>('settings:save', patch);
    if (r.ok && r.settings) {
      setS(r.settings);
      window.dispatchEvent(new CustomEvent('pop-phone-settings', { detail: r.settings }));
    } else if (!r.ok) {
      setS(before);
      window.dispatchEvent(new CustomEvent('pop-phone-settings', { detail: before }));
      setToast(r.err ? t(r.err) : t('err_unavailable'));
      setTimeout(() => setToast(''), 2400);
    }
  };
  const preview = (ring: string, vol: number) => {
    audio.current?.pause();
    try {
      const a = new Audio(file('sounds', ring));
      a.volume = Math.max(0, Math.min(1, vol / 100));
      void a.play()?.catch(() => {});
      audio.current = a;
      setTimeout(() => { if (audio.current === a) a.pause(); }, 2500);
    } catch { /* pas de son */ }
  };
  const setVol = (v: number) => {
    setS((x) => ({ ...x, vol: v }));
    if (volTimer.current) clearTimeout(volTimer.current);
    volTimer.current = setTimeout(() => void save({ vol: v }), 400);
  };
  const openBlocked = async () => {
    setPage('blocked');
    const r = await nui.call<NuiResult & { blocked?: string[] }>('messages:threads');
    setBlocked(r.ok ? r.blocked ?? [] : []);
  };
  const unblock = async (n: string) => {
    const r = await nui.call<NuiResult & { blocked?: string[] }>('messages:block', { phone: n, on: false });
    if (r.ok) setBlocked(r.blocked ?? []);
  };

  if (page === 'blocked') {
    return (
      <div data-app="reglages" style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', background: c.bg, color: c.fg }}>
        <CompactHeader title={t('set_blocked')} large={false} onBack={() => setPage('main')} backLabel={t('app_reglages')} />
        <div className="scroll" style={{ flexGrow: 1, overflowY: 'auto', paddingTop: 16 }}>
          <Group>
            {blocked !== null && blocked.length === 0 && <Row title={<span style={{ color: c.sub }}>{t('set_blocked_empty')}</span>} last />}
            {(blocked ?? []).map((n, i) => (
              <Row key={n} title={n} last={i === (blocked ?? []).length - 1}
                control={<button type="button" onClick={() => void unblock(n)} style={{ all: 'unset', cursor: 'pointer', color: 'var(--accent)', fontSize: 16 }}>{t('set_unblock')}</button>} />
            ))}
          </Group>
        </div>
      </div>
    );
  }

  return (
    <div data-app="reglages" style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', background: c.bg, color: c.fg }}>
      <CompactHeader title={t('app_reglages')} />
      <div className="scroll" style={{ flexGrow: 1, overflowY: 'auto', paddingBottom: 'calc(var(--safe-bottom, 0px) + 20px)' }}>
        <Group>
          <Row icon={<Avatar text="P" bg="linear-gradient(160deg,#5d90ec,#2a3f7a)" size={50} />} title={<b>{t('os_name')}</b>} sub={d.number ?? ''} last />
        </Group>

        <Group header={t('set_wallpaper')}>
          <div style={{ display: 'flex', gap: 10, padding: 12, overflowX: 'auto' }}>
            {walls.map((w, i) => {
              const on = s.wall === w;
              return (
                <button key={w} type="button" aria-pressed={on} aria-label={t('set_wallpaper_n', i + 1)} onClick={() => void save({ wall: w })}
                  style={{ all: 'unset', cursor: 'pointer', flexShrink: 0, width: 62, height: 128, borderRadius: 12, backgroundImage: `url("${file('wallpapers', w)}")`, backgroundSize: 'cover', backgroundPosition: 'center', boxShadow: on ? '0 0 0 3px var(--accent)' : `inset 0 0 0 1px ${c.sep}` }} />
              );
            })}
          </div>
          <Row title={<span style={{ color: 'var(--accent)' }}>{t('set_wallpaper_photo')}</span>} onClick={() => openOtherApp('photos')} last />
        </Group>

        <Group header={t('set_ringtone')}>
          {rings.map((r, i) => (
            <Row key={r} title={t('set_ringtone_n', i + 1)} onClick={() => { preview(r, s.vol); if (s.ring !== r) void save({ ring: r }); }}
              control={<span aria-hidden="true" style={{ color: 'var(--accent)', fontSize: 18, fontWeight: 700, width: 18 }}>{s.ring === r ? '✓' : ''}</span>} />
          ))}
          <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '6px 16px 10px' }}>
            <span style={{ fontSize: 15, color: c.sub, flexShrink: 0 }}>{t('set_volume')}</span>
            <Slider value={s.vol} onChange={setVol} label={t('set_volume')} />
          </div>
        </Group>

        <Group>
          <Row title={t('set_silent')} control={<Switch on={s.silent} onChange={(v) => void save({ silent: v })} label={t('set_silent')} />} />
          <Row title={t('set_dark')} control={<Switch on={s.dark} onChange={(v) => void save({ dark: v })} label={t('set_dark')} />} last />
        </Group>

        <Group>
          <Row title={t('set_blocked')} onClick={() => void openBlocked()} last />
        </Group>

        <Group header={t('set_about')}>
          <Row title={t('set_number')} value={d.number ?? ''} />
          <Row title={t('set_about')} value={t('os_name')} last />
        </Group>
      </div>
      <Toast text={toast} />
    </div>
  );
}
