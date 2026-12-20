import { useSyncExternalStore } from 'react';
import type { CallState, GameClock, PhoneBoot, PhoneSettings, RecentNotif } from './types';

// État du téléphone, hors React. Remis à zéro à chaque ouverture (sauf l'appel en cours, qui survit à la fermeture).

export type Screen = 'locked' | 'home' | 'app';

export interface Banner {
  key: number;
  kind: 'message' | 'alert' | 'info';
  app: string;
  title: string;
  body: string;
  /** Données de l'action (numéro de l'expéditeur, position d'une alerte). */
  from?: string;
  x?: number;
  y?: number;
}

export interface PhoneOS {
  open: boolean;
  boot: PhoneBoot | null;
  settings: PhoneSettings;
  lang: string;
  rtl: boolean;
  accent: string | null;
  locale: Record<string, unknown>;
  screen: Screen;
  app: string | null;
  appData: unknown;
  /** Change à chaque ouverture d'appli : remonte l'appli même si c'est la même. */
  appKey: number;
  badges: Record<string, number>;
  notifs: RecentNotif[];
  banner: Banner | null;
  call: CallState | null;
  /** Date.now() du passage de l'appel à `active` (durée de la pastille). */
  callSince: number;
  clock: GameClock | null;
  clockAt: number;
}

export const DEFAULT_SETTINGS: PhoneSettings = { wall: 'pop-1.webp', ring: 'ring-1.ogg', vol: 70, silent: false, dark: true };

const initial = (): PhoneOS => ({
  open: false, boot: null, settings: DEFAULT_SETTINGS, lang: 'fr', rtl: false, accent: null, locale: {},
  screen: 'locked', app: null, appData: undefined, appKey: 0, badges: {}, notifs: [], banner: null,
  call: null, callSince: 0, clock: null, clockAt: 0,
});

let state: PhoneOS = initial();
const subs = new Set<() => void>();

export const phone = {
  get: (): PhoneOS => state,
  set: (patch: Partial<PhoneOS>): void => {
    state = { ...state, ...patch };
    for (const f of subs) f();
  },
  /** Tests : remise à zéro complète. */
  reset: (): void => {
    state = initial();
    for (const f of subs) f();
  },
  subscribe: (f: () => void): (() => void) => {
    subs.add(f);
    return () => subs.delete(f);
  },
};

export function usePhone<T>(pick: (s: PhoneOS) => T): T {
  return useSyncExternalStore(phone.subscribe, () => pick(state), () => pick(state));
}
