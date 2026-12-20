import type { AppManifest } from '../../kit';

/** Appli du téléphone seulement (mise en page compact). */
export const manifest: AppManifest = {
  id: 'banque',
  nameKey: 'app_banque',
  domain: 'personal',
  load: () => import('./index'),
};
