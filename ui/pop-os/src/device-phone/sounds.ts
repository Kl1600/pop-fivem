import { assetUrl } from './nui';

// Sonnerie et son de SMS (fichiers ../sounds/ de la ressource). Rien ne joue au repos.

let ringing: HTMLAudioElement | null = null;

const volume = (v: number | undefined): number => Math.max(0, Math.min(1, (typeof v === 'number' ? v : 70) / 100));

/** Lance la sonnerie en boucle (sans effet si elle joue déjà). */
export function startRing(file: string, vol?: number): void {
  if (ringing) return;
  try {
    const a = new Audio(assetUrl('sounds', file));
    a.loop = true;
    a.volume = volume(vol);
    void a.play()?.catch(() => {});
    ringing = a;
  } catch {
    ringing = null;
  }
}

export function stopRing(): void {
  if (!ringing) return;
  try { ringing.pause(); } catch { /* déjà arrêtée */ }
  ringing = null;
}

export const isRinging = (): boolean => ringing !== null;

/** Joue un son court (SMS, aperçu de sonnerie). */
export function playOnce(file: string, vol?: number): void {
  try {
    const a = new Audio(assetUrl('sounds', file));
    a.volume = volume(vol);
    void a.play()?.catch(() => {});
  } catch { /* pas de son */ }
}
