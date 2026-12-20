import type { AppManifest } from '../../kit';

/** Appli du téléphone seulement (mise en page compact). */
export const manifest: AppManifest = {
  id: 'services',
  nameKey: 'app_services',
  domain: 'personal',
  load: () => import('./index'),
};
