import { useEffect, useState } from 'react';
import { duration, useT } from '../kit';
import { Ico, P } from './icons';
import type { CallState } from './types';

/** Pastille hors focus, téléphone fermé : appel entrant (avec l'astuce d'ouverture) ou en cours (durée). */
export function CallPill({ call, since }: { call: CallState; since: number }) {
  const t = useT();
  const active = call.state === 'active';
  const [secs, setSecs] = useState(() => (active && since ? Math.floor((Date.now() - since) / 1000) : 0));
  // Seule minuterie quand le téléphone est fermé : 1 s, pendant un appel actif.
  useEffect(() => {
    if (!active) return;
    const tick = () => setSecs(since ? Math.max(0, Math.floor((Date.now() - since) / 1000)) : 0);
    tick();
    const id = setInterval(tick, 1000);
    return () => clearInterval(id);
  }, [active, since]);
  const who = call.name || call.from;
  const incoming = call.state === 'ring' && !call.out;
  return (
    <div className="pp-pill" data-pill={call.state} role="status">
      <span className={`pp-dot ${incoming ? 'ring' : ''}`}><Ico d={P.phone} size={18} color="#fff" /></span>
      <span style={{ minWidth: 0, display: 'flex', flexDirection: 'column', gap: 1 }}>
        <b style={{ fontSize: 14, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{incoming ? t('call_pill_incoming', who) : t('call_pill_active', who)}</b>
        <span style={{ fontSize: 13, opacity: 0.7, fontVariantNumeric: 'tabular-nums' }}>{active ? duration(secs) : incoming ? t('call_open_hint') : t('tel.ringing')}</span>
      </span>
    </div>
  );
}
