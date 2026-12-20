import { useRef, type PointerEvent } from 'react';
import { AppIcon, clock, useT } from '../kit';
import type { RecentNotif } from './types';

/** Écran verrouillé : heure et date du jeu, dernières notifications. Un clic, un glissement vers le haut ou Entrée déverrouille. */
export function LockScreen({ time, date, notifs, onUnlock }: { time: string; date: string; notifs: RecentNotif[]; onUnlock: () => void }) {
  const t = useT();
  const start = useRef<number | null>(null);
  const down = (e: PointerEvent) => { start.current = e.clientY; };
  const move = (e: PointerEvent) => {
    if (start.current !== null && start.current - e.clientY > 40) { start.current = null; onUnlock(); }
  };
  const list = notifs.slice(0, 5);
  return (
    <div className="pp-lock" data-lock="1" role="button" aria-label={t('lock_hint')} onClick={onUnlock} onPointerDown={down} onPointerMove={move} onPointerUp={() => { start.current = null; }}>
      <span className="pp-date">{date}</span>
      <span className="pp-clock">{time}</span>
      <div className="pp-notifs" aria-live="polite">
        {list.length === 0 && <span style={{ alignSelf: 'center', fontSize: 14, opacity: 0.7 }}>{t('lock_empty')}</span>}
        {list.map((n, i) => (
          <div key={`${n.app}-${n.at}-${i}`} className="pp-notif" data-notif={n.app}>
            <AppIcon appId={n.app} size={34} />
            <span style={{ flexGrow: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 1 }}>
              <span style={{ display: 'flex', justifyContent: 'space-between', gap: 8 }}>
                <b style={{ fontSize: 15, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{n.title}</b>
                <span style={{ fontSize: 12, opacity: 0.6, flexShrink: 0 }}>{n.at > 0 ? clock(n.at) : ''}</span>
              </span>
              <span style={{ fontSize: 14, opacity: 0.85, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{n.body}</span>
            </span>
          </div>
        ))}
      </div>
      <div className="pp-lockfoot pp-blur">
        <span className="pp-hint">{t('lock_hint')}</span>
        <span aria-hidden="true" style={{ width: 134, height: 5, borderRadius: 3, background: '#fff' }} />
      </div>
    </div>
  );
}
