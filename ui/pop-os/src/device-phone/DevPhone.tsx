import { useEffect } from 'react';
import { openApp, unlock } from './actions';
import { inGame } from './nui';
import { usePhone } from './store';

// Outil de développement (navigateur seulement, jamais monté en jeu) : décor de fond, ouverture simulée, scènes pour les
// captures : ?scene=lock|home|call|call-active|messages|thread|bank|services|settings|contacts|photos & lang= & dark=0|1.

function post(action: string, data: unknown): void {
  window.postMessage({ action, data }, '*');
}

async function openMock(): Promise<void> {
  const { mockOpen } = await import('./mock');
  const q = new URLSearchParams(location.search);
  const lang = q.get('lang') ?? 'fr';
  const dark = q.get('dark') !== '0';
  const base = mockOpen({ lang, rtl: lang === 'ar' });
  post('phone:open', { ...base, settings: { ...base.settings, dark } });
  const scene = q.get('scene') ?? 'lock';
  await new Promise((r) => setTimeout(r, 60));
  if (scene !== 'lock') unlock();
  if (scene === 'call') post('phone:call', { id: 77, state: 'ring', from: '555-0187', name: 'Mia Lopez', silent: true, open: true });
  if (scene === 'call-active') openApp('telephone', { call: { id: 78, state: 'active', from: '555-0187', out: true } });
  if (scene === 'messages') openApp('messages');
  if (scene === 'thread') openApp('messages', { to: '555-0187' });
  if (scene === 'bank') openApp('banque');
  if (scene === 'services') openApp('services');
  if (scene === 'settings') openApp('reglages');
  if (scene === 'contacts') openApp('contacts');
  if (scene === 'photos') openApp('photos');
  if (scene === 'recents') openApp('telephone');
  if (scene === 'camera') openApp('camera');
  if (scene === 'banner') {
    setTimeout(() => post('phone:message', { id: 900, from: '555-0123', name: 'Sam Leroy', to: '555-0142', kind: 'text', body: 'Je suis devant chez toi.', at: Math.floor(Date.now() / 1000), silent: true, open: true }), 120);
  }
  if (scene === 'pill') {
    post('phone:close', {});
    post('phone:call', { id: 79, state: 'ring', from: '555-0187', name: 'Mia Lopez', silent: true, open: false });
  }
}

/** Décor neutre (développement) : ciel du soir et ville, pour juger le téléphone posé sur le jeu. */
const BACKDROP = 'linear-gradient(180deg,#2b3550 0%,#58607a 38%,#c28b6a 58%,#3a3530 60%,#24221f 100%)';

export function DevPhone() {
  const open = usePhone((s) => s.open);
  useEffect(() => { if (!inGame()) void openMock(); }, []);
  if (inGame()) return null;
  return (
    <>
      <div aria-hidden="true" style={{ position: 'fixed', inset: 0, zIndex: -1, background: BACKDROP }} />
      {!open && <button onClick={() => void openMock()} style={{ position: 'fixed', top: 12, left: 12, padding: '8px 14px', borderRadius: 8, background: '#222', color: '#fff', font: '14px sans-serif' }}>{'POP OS'}</button>}
    </>
  );
}
