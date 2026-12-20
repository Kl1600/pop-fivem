// Capacités passées aux applis partagées sur le téléphone (SPEC 7.5). Absentes sur la tablette = tout activé.

export function capsFor(app: string, apps: readonly string[]): Record<string, boolean> | undefined {
  switch (app) {
    case 'messages':
      return { groups: false, pins: false, attachPhoto: apps.includes('photos'), attachContact: false, attachLocation: true, block: true };
    case 'telephone':
      return { voicemail: true, callControls: false };
    case 'contacts':
      return { extraFields: false, share: false };
    case 'photos':
      return { albums: false, rating: false, filters: false, trash: false, wallpaper: true };
    case 'camera':
      return { modes: false };
    default:
      return undefined;
  }
}
