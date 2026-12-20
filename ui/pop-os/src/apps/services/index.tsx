import { useState } from 'react';
import { Button, CompactHeader, Group, Toast, palette, type AppProps, type NuiResult } from '../../kit';

// Services (téléphone) : appeler la police, les urgences ou un mécano avec un court message. Le serveur prend la position.

interface Service { id: string; color?: string; icon?: string }

/** Jeu d'icônes à traits simples ; un id inconnu prend l'icône générique. */
const ICONS: Record<string, string> = {
  shield: 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z',
  cross: 'M9 3h6v6h6v6h-6v6H9v-6H3V9h6z',
  wrench: 'M14.5 6.5a4 4 0 0 0 5 5L21 13l-8 8-3-3 8-8M14.5 6.5L13 5a4 4 0 0 1 5 5M3 21l7-7',
  generic: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 8v5M12 16h.01',
};

export function ServiceIcon({ icon, size = 24 }: { icon?: string; size?: number }) {
  return (
    <svg aria-hidden="true" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
      <path d={ICONS[icon ?? ''] ?? ICONS.generic} />
    </svg>
  );
}

export default function App({ t, dark, nui, data }: AppProps) {
  const c = palette(dark);
  const services = ((data as { services?: Service[] } | undefined)?.services ?? []).filter((s) => typeof s.id === 'string');
  const [sel, setSel] = useState<string | null>(null);
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [toast, setToast] = useState('');
  const flash = (s: string) => { setToast(s); setTimeout(() => setToast(''), 2800); };
  const nameOf = (id: string) => { const k = `service_${id}`; const v = t(k); return v === k ? id : v; };

  const send = async () => {
    if (!sel || busy) return;
    setBusy(true);
    const r = await nui.call<NuiResult & { wait?: number }>('services:call', { id: sel, text: text.trim() });
    setBusy(false);
    if (r.ok) { flash(t('service_sent')); setText(''); setSel(null); } else flash(r.err ? t(r.err, r.wait ?? '') : t('err_unavailable'));
  };

  return (
    <div data-app="services" style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', background: c.bg, color: c.fg }}>
      <CompactHeader title={t('services_title')} />
      <div className="scroll" style={{ flexGrow: 1, overflowY: 'auto', paddingBottom: 'calc(var(--safe-bottom, 0px) + 20px)' }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10, padding: '4px 16px 20px' }}>
          {services.map((s) => {
            const on = sel === s.id;
            return (
              <button key={s.id} type="button" aria-pressed={on} data-service={s.id} onClick={() => setSel(on ? null : s.id)}
                style={{ all: 'unset', cursor: 'pointer', boxSizing: 'border-box', display: 'flex', alignItems: 'center', gap: 14, padding: '12px 14px', borderRadius: 16, background: c.cell, boxShadow: on ? `inset 0 0 0 2px ${s.color ?? 'var(--accent)'}` : 'none' }}>
                <span style={{ width: 46, height: 46, borderRadius: 13, background: s.color ?? '#8e8e93', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><ServiceIcon icon={s.icon} /></span>
                <span style={{ fontSize: 18, fontWeight: 600, flexGrow: 1 }}>{nameOf(s.id)}</span>
                <span aria-hidden="true" style={{ width: 22, height: 22, borderRadius: 11, boxShadow: `inset 0 0 0 2px ${on ? (s.color ?? 'var(--accent)') : c.sep}`, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  {on && <span style={{ width: 12, height: 12, borderRadius: 6, background: s.color ?? 'var(--accent)' }} />}
                </span>
              </button>
            );
          })}
        </div>
        <Group footer={t('service_position')}>
          <textarea aria-label={t('service_hint')} placeholder={t('service_hint')} value={text} maxLength={200} onChange={(e) => setText(e.target.value.replace(/[\r\n]+/g, ' '))}
            style={{ all: 'unset', display: 'block', boxSizing: 'border-box', width: '100%', minHeight: 96, padding: '12px 14px', fontSize: 16, lineHeight: 1.35, color: c.fg, whiteSpace: 'pre-wrap' }} />
        </Group>
        <div style={{ padding: '0 16px' }}>
          <Button disabled={!sel || busy} onClick={() => void send()} style={{ width: '100%', height: 50, borderRadius: 14, background: sel ? (services.find((s) => s.id === sel)?.color ?? 'var(--accent)') : 'var(--accent)' }}>{t('service_send')}</Button>
        </div>
      </div>
      <Toast text={toast} />
    </div>
  );
}
