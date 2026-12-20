import { StrictMode, Suspense, lazy } from 'react';
import { createRoot } from 'react-dom/client';
import './kit/tokens.css';
import { inGame } from './device-phone/nui';
import { PhoneHost } from './device-phone/PhoneShell';

// Point d'entrée du téléphone (pop_phone). Outil de développement : chunk séparé, jamais téléchargé en jeu.
const DevPhone = lazy(() => import('./device-phone/DevPhone').then((m) => ({ default: m.DevPhone })));

createRoot(document.getElementById('root') as HTMLElement).render(
  <StrictMode>
    <PhoneHost />
    {!inGame() && <Suspense fallback={null}><DevPhone /></Suspense>}
  </StrictMode>,
);
