import type { TFn } from '../kit';
import en from '../i18n/en';

// `t()` du téléphone. Ordre : textes Lua (le serveur peut tout surcharger), table partagée de l'interface dans la langue,
// anglais, puis la clé brute. `%s` et `%d` sont remplacés dans l'ordre. Seule la table de la langue utilisée est
// téléchargée (chunk à part), l'anglais est dans le point d'entrée.

export type Table = Record<string, string>;

const LOADERS: Record<string, () => Promise<{ default: Table }>> = {
  fr: () => import('../i18n/fr'), es: () => import('../i18n/es'), de: () => import('../i18n/de'), ar: () => import('../i18n/ar'),
  it: () => import('../i18n/it'), pt: () => import('../i18n/pt'), nl: () => import('../i18n/nl'), pl: () => import('../i18n/pl'), tr: () => import('../i18n/tr'),
};

const cache = new Map<string, Table>([['en', en]]);

/** Table de la langue si elle est déjà chargée. */
export const tableOf = (lang: string): Table | undefined => cache.get(lang);

/** Charge la table de la langue (une fois). Langue inconnue : l'anglais. */
export async function loadTable(lang: string): Promise<Table> {
  const have = cache.get(lang);
  if (have) return have;
  const load = LOADERS[lang];
  if (!load) return en;
  try {
    const t = (await load()).default;
    cache.set(lang, t);
    return t;
  } catch {
    return en;
  }
}

export function makePhoneT(lang: string, lua: Record<string, unknown> = {}, table: Table = cache.get(lang) ?? en): TFn {
  return (key, ...args) => {
    const l = lua[key];
    let text: string | undefined = typeof l === 'string' ? l : undefined;
    if (text === undefined) text = table[key];
    if (text === undefined) text = en[key];
    if (text === undefined) return key;
    let i = 0;
    return text.replace(/%[sd]/g, (m) => (i < args.length ? String(args[i++]) : m));
  };
}
