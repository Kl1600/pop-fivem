import { memo } from 'react';
import { AppIcon, useT } from '../kit';
import { DOCK, GRID, visible } from './registry';

function Badge({ n }: { n: number | undefined }) {
  if (!n) return null;
  return <span className="pp-badge" data-badge="1">{n > 99 ? '99+' : n}</span>;
}

/** Accueil : grille de 4 colonnes et dock de 4 applis (ordre fixe, les applis absentes sont retirées). */
export const Home = memo(function Home({ apps, badges, onOpen }: { apps: string[]; badges: Record<string, number>; onOpen: (id: string) => void }) {
  const t = useT();
  const grid = visible(GRID, apps);
  const dock = visible(DOCK, apps);
  return (
    <div data-home="1" style={{ position: 'absolute', inset: 0 }}>
      <div className="pp-grid">
        {grid.map((id) => (
          <button key={id} type="button" className="pp-icon" data-app-icon={id} onClick={() => onOpen(id)} aria-label={t(`app_${id}`)}>
            <span style={{ position: 'relative', display: 'block' }}><AppIcon appId={id} size={62} /><Badge n={badges[id]} /></span>
            <span className="pp-label">{t(`app_${id}`)}</span>
          </button>
        ))}
      </div>
      <div className="pp-dock pp-blur" data-dock={dock.length}>
        {dock.map((id) => (
          <button key={id} type="button" className="pp-icon" data-app-icon={id} onClick={() => onOpen(id)} aria-label={t(`app_${id}`)}>
            <span style={{ position: 'relative', display: 'block' }}><AppIcon appId={id} size={62} /><Badge n={badges[id]} /></span>
          </button>
        ))}
      </div>
    </div>
  );
});
