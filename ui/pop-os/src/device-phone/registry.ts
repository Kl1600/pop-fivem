import type { AppManifest } from '../kit';
import { manifest as m_banque } from '../apps/banque/manifest';
import { manifest as m_camera } from '../apps/camera/manifest';
import { manifest as m_contacts } from '../apps/contacts/manifest';
import { manifest as m_messages } from '../apps/messages/manifest';
import { manifest as m_photos } from '../apps/photos/manifest';
import { manifest as m_reglages } from '../apps/reglages-tel/manifest';
import { manifest as m_services } from '../apps/services/manifest';
import { manifest as m_telephone } from '../apps/telephone/manifest';

// Applis du téléphone (SPEC 7.4). L'id `reglages` du serveur ouvre l'appli `reglages-tel` (la tablette garde la sienne).

const BY_ID: Record<string, AppManifest> = {
  telephone: m_telephone,
  messages: m_messages,
  contacts: m_contacts,
  camera: m_camera,
  photos: m_photos,
  reglages: m_reglages,
  banque: m_banque,
  services: m_services,
};

/** Ordre fixe de l'accueil. */
export const DOCK = ['telephone', 'messages', 'camera', 'reglages'] as const;
export const GRID = ['contacts', 'photos', 'banque', 'services'] as const;

export function phoneApp(id: string): AppManifest | undefined {
  return BY_ID[id];
}

/** Applis visibles d'une rangée (dock ou grille) : les absentes sont retirées, les suivantes se tassent. */
export function visible(row: readonly string[], apps: readonly string[]): string[] {
  return row.filter((id) => apps.includes(id) && BY_ID[id] !== undefined);
}
