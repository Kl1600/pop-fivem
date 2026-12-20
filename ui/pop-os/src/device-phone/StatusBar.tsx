import { memo } from 'react';
import { useT } from '../kit';
import { hhmm } from './clock';
import { Ico, P } from './icons';

/** Barre d'état : heure du jeu à gauche (masquée sur l'écran verrouillé, qui affiche la grande horloge), silencieux à droite. */
export const StatusBar = memo(function StatusBar({ h, m, silent, showTime, light }: { h: number; m: number; silent: boolean; showTime: boolean; light: boolean }) {
  const t = useT();
  return (
    <div className="pp-status" data-status="1" style={{ color: light ? '#000' : '#fff' }}>
      <span className="pp-time">{showTime ? hhmm(h, m) : ''}</span>
      <span className="pp-icons">
        {silent && <span role="img" aria-label={t('set_silent')} style={{ display: 'flex' }}><Ico d={P.silent} size={17} width={2.2} /></span>}
      </span>
    </div>
  );
});
