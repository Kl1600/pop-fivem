// Contrat Lua <-> page du téléphone (SPEC pop_phone, sections 4.1 et 5).

export interface PhoneSettings {
  wall: string;
  ring: string;
  vol: number;
  silent: boolean;
  dark: boolean;
}

export interface RecentNotif {
  app: string;
  title: string;
  body: string;
  /** Secondes (heure réelle du serveur). */
  at: number;
}

export interface ServiceDef {
  id: string;
  color?: string;
  icon?: string;
}

export interface CallState {
  id: number;
  state: 'ring' | 'active' | 'end';
  from: string;
  name?: string;
  /** Je suis l'appelant. */
  out?: boolean;
  why?: string;
}

export interface PhoneBoot {
  number: string;
  settings: PhoneSettings;
  apps: string[];
  badges: Record<string, number>;
  recent: RecentNotif[];
  services: ServiceDef[];
  wallpapers: string[];
  ringtones: string[];
  currency: string;
  call?: CallState | null;
}

export interface GameClock {
  h: number;
  m: number;
  day: number;
  /** GetClockMonth : 0 à 11. */
  month: number;
  year: number;
  msPerMin: number;
}

export interface PhoneOpen extends PhoneBoot {
  clock: GameClock;
  lang?: string;
  rtl?: boolean;
  accent?: string;
  ring?: { id: number; from: string; name?: string };
}

export interface PushMessage {
  id: number;
  from: string;
  name?: string;
  to: string;
  kind: string;
  body: string;
  at: number;
  silent?: boolean;
  sys?: boolean;
  vol?: number;
  open?: boolean;
}

export interface PushCall extends CallState {
  silent?: boolean;
  ringFile?: string;
  vol?: number;
  open?: boolean;
}

export interface PushAlert {
  id: number;
  service: string;
  from: string;
  text: string;
  x: number;
  y: number;
  open?: boolean;
}

export interface ReadyReply {
  ok: boolean;
  locale?: Record<string, unknown>;
  rtl?: boolean;
  accent?: string;
  lang?: string;
}
