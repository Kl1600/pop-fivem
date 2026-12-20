import { defineConfig, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import { existsSync, readFileSync } from 'node:fs';
import { extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

// Téléphone (pop_phone) : même source que POP Tab, entrée phone.html, sortie versionnée de la ressource.
const res = fileURLToPath(new URL('../../resources/[pop]/pop_phone', import.meta.url));
const outDir = join(res, 'web/dist');

/** Lit `locales/<lang>.lua` (lignes `clé = 'texte'`) : développement seulement, pour que le mode démo ait les textes du Lua. */
function readLua(lang: string): Record<string, string | boolean> {
  const file = join(res, 'locales', `${lang}.lua`);
  const out: Record<string, string | boolean> = {};
  if (!/^[a-z]{2}$/.test(lang) || !existsSync(file)) return out;
  for (const line of readFileSync(file, 'utf8').split('\n')) {
    const m = /^\s*([a-z_][a-z0-9_]*)\s*=\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)"|(true|false))\s*,/.exec(line);
    if (!m) continue;
    const v = m[4] ? m[4] === 'true' : (m[2] ?? m[3] ?? '').replace(/\\(.)/g, '$1');
    out[m[1]!] = v;
  }
  return out;
}

const TYPES: Record<string, string> = { '.webp': 'image/webp', '.ogg': 'audio/ogg', '.png': 'image/png', '.jpg': 'image/jpeg' };

function devAssets(): Plugin {
  return {
    name: 'phone-dev-assets',
    apply: 'serve',
    transformIndexHtml: (html: string) => html.replace(/<meta http-equiv="Content-Security-Policy"[^>]*>\s*/, ''),
    configureServer(server) {
      server.middlewares.use((req, resp, next) => {
        const url = new URL(req.url ?? '/', 'http://dev.local');
        if (url.pathname === '/' ) { resp.statusCode = 302; resp.setHeader('Location', '/phone.html' + url.search); resp.end(); return; }
        if (url.pathname === '/__phone_locale') {
          const lang = url.searchParams.get('lang') ?? 'fr';
          resp.setHeader('Content-Type', 'application/json');
          resp.end(JSON.stringify({ ...readLua('en'), ...readLua(lang) }));
          return;
        }
        const m = /^\/(wallpapers|sounds)\/([\w.-]+)$/.exec(url.pathname);
        if (m) {
          const file = join(res, 'web', m[1]!, m[2]!);
          if (existsSync(file)) { resp.setHeader('Content-Type', TYPES[extname(file)] ?? 'application/octet-stream'); resp.end(readFileSync(file)); return; }
        }
        next();
      });
    },
  };
}

/** La page construite s'appelle index.html (ui_page de pop_phone). */
function renameHtml(): Plugin {
  return {
    name: 'phone-index-html',
    apply: 'build',
    enforce: 'post',
    generateBundle(_, bundle) {
      const page = bundle['phone.html'];
      if (page) { page.fileName = 'index.html'; }
    },
  };
}

export default defineConfig({
  base: './',
  plugins: [react(), devAssets(), renameHtml()],
  build: {
    outDir,
    emptyOutDir: true,
    target: 'chrome103',
    modulePreload: { polyfill: false },
    assetsInlineLimit: 0,
    sourcemap: false,
    rollupOptions: { input: fileURLToPath(new URL('./phone.html', import.meta.url)) },
  },
});
