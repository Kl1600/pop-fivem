import type { GameClock } from './types';

// Heure du jeu calculée depuis l'instantané `clock` de `phone:open` : aucune requête, une minuterie seulement téléphone ouvert.

export interface GameTime {
  h: number;
  m: number;
  /** Date du jeu (année, mois 0-11, jour) pour l'affichage. */
  date: Date;
  /** Millisecondes réelles avant la prochaine minute du jeu. */
  nextIn: number;
}

/** Heure du jeu à l'instant `now` (ms réelles), l'instantané ayant été reçu à `at`. */
export function gameTime(c: GameClock, at: number, now: number): GameTime {
  const per = c.msPerMin > 0 ? c.msPerMin : 2000;
  const elapsed = Math.max(0, now - at);
  const mins = Math.floor(elapsed / per);
  const base = new Date(Date.UTC(c.year, c.month, c.day, c.h, c.m));
  const d = new Date(base.getTime() + mins * 60000);
  return {
    h: d.getUTCHours(),
    m: d.getUTCMinutes(),
    date: new Date(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()),
    nextIn: Math.max(50, per - (elapsed % per)),
  };
}

export const hhmm = (h: number, m: number): string => `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;

/** Date longue dans la langue (« samedi 20 décembre »). */
export function longDate(d: Date, lang: string): string {
  try {
    return d.toLocaleDateString(lang, { weekday: 'long', day: 'numeric', month: 'long' });
  } catch {
    return d.toDateString();
  }
}
