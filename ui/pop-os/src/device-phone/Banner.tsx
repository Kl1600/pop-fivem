import { AppIcon, useT } from '../kit';
import type { Banner as BannerData } from './store';

/** Bannière de notification (SMS, alerte de service avec bouton d'itinéraire). */
export function Banner({ b, blur, onOpen, onGps, onClose }: { b: BannerData; blur: boolean; onOpen: () => void; onGps: () => void; onClose: () => void }) {
  const t = useT();
  const alert = b.kind === 'alert';
  const title = alert ? t('alert_received', t(`service_${b.title}`), b.from ?? '') : b.title;
  return (
    <div role="status" data-banner={b.kind} className={`pp-banner ${blur ? 'pp-blur' : 'solid'}`} onClick={alert ? onClose : onOpen}>
      <AppIcon appId={b.app} size={38} />
      <span style={{ flexGrow: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
        <b style={{ fontSize: 15, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{title}</b>
        <span style={{ fontSize: 14, opacity: 0.85, display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{b.body}</span>
      </span>
      {alert && (
        <button type="button" onClick={(e) => { e.stopPropagation(); onGps(); }} style={{ flexShrink: 0, height: 34, padding: '0 14px', borderRadius: 17, background: 'var(--accent)', color: '#fff', fontSize: 14, fontWeight: 600, display: 'flex', alignItems: 'center' }}>
          {t('alert_gps')}
        </button>
      )}
    </div>
  );
}
