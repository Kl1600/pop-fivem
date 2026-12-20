import type { AppManifest } from '../../kit';

/** Réglages du téléphone (mise en page compact). La tablette garde src/apps/reglages. */
export const manifest: AppManifest = {
  id: 'reglages',
  nameKey: 'app_reglages',
  domain: 'personal',
  system: true,
  load: () => import('./index'),
};
