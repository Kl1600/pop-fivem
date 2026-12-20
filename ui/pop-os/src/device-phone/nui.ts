import type { NuiApi, NuiResult } from '../kit';

// Pont NUI du téléphone : `phone:*` dans les deux sens. Hors jeu (navigateur de développement, robot), réponses simulées.

declare global {
  interface Window {
    GetParentResourceName?: () => string;
  }
}

export const inGame = (): boolean => typeof window !== 'undefined' && typeof window.GetParentResourceName === 'function';

/** Journal des appels (développement) : `window.__phoneCalls`. */
function record(name: string, data: unknown): void {
  const w = window as unknown as { __phoneCalls?: Array<{ name: string; data: unknown }> };
  const inner = name === 'phone:relay' && data !== null && typeof data === 'object' ? (data as { name?: unknown; data?: unknown }) : null;
  (w.__phoneCalls ??= []).push(inner && typeof inner.name === 'string' ? { name: inner.name, data: inner.data } : { name, data });
}

/** Appel d'un RegisterNUICallback (`phone:<nom>`). */
export async function fetchPhone<T = unknown>(name: string, data?: unknown): Promise<T | null> {
  if (!inGame()) {
    if (import.meta.env.DEV) record(name, data);
    const { simulate } = await import('./mock');
    return (await simulate(name, data)) as T | null;
  }
  try {
    const res = await fetch(`https://${window.GetParentResourceName!()}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data === undefined ? {} : data),
    });
    return (await res.json()) as T;
  } catch {
    return null;
  }
}

/** Écoute `SendNUIMessage` : seuls les messages `phone:*` sont gardés (les messages `pop:*` du kit sont ignorés). */
export function onPhoneMessage(handler: (action: string, data: unknown) => void): () => void {
  const listener = (e: MessageEvent) => {
    const msg = e.data as { action?: unknown; data?: unknown } | null;
    if (!msg || typeof msg.action !== 'string' || !msg.action.startsWith('phone:')) return;
    handler(msg.action.slice('phone:'.length), msg.data);
  };
  window.addEventListener('message', listener);
  return () => window.removeEventListener('message', listener);
}

/** API remise aux applis : `call` -> relais `phone:relay` (liste blanche côté Lua), `post` -> `phone:<action>`. */
export const phoneNui: NuiApi = {
  call: async <T extends NuiResult = NuiResult>(name: string, data?: unknown) => {
    const res = await fetchPhone<T>('phone:relay', { name, data });
    return (res ?? { ok: false, err: 'err_timeout' }) as T;
  },
  post: (action, data) => fetchPhone(action.startsWith('phone:') ? action : `phone:${action}`, data) as Promise<never>,
};

/** Chemin d'un fichier de la ressource (fonds d'écran, sons) depuis web/dist/index.html. */
export const assetUrl = (dir: 'wallpapers' | 'sounds', file: string): string => `../${dir}/${encodeURIComponent(file)}`;
