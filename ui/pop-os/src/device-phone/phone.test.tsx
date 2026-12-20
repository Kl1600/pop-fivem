import { act, fireEvent, render, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { openApp, unlock } from './actions';
import { capsFor } from './caps';
import { gameTime } from './clock';
import { makePhoneT } from './i18n';
import { mockOpen, seedPhone } from './mock';
import { PhoneHost } from './PhoneShell';
import { DOCK, GRID, visible } from './registry';
import { phone } from './store';

function send(action: string, data: unknown): void {
  act(() => { window.dispatchEvent(new MessageEvent('message', { data: { action, data } })); });
}

beforeEach(() => { phone.reset(); seedPhone(); });
afterEach(() => { phone.reset(); document.documentElement.dir = 'ltr'; });

describe('pop_phone : système appareil', () => {
  it('rendu sans erreur, écran verrouillé puis accueil (clic)', async () => {
    const { container } = render(<PhoneHost />);
    expect(container.querySelector('[data-phone]')).toBeNull();
    send('phone:open', mockOpen());
    expect(container.querySelector('[data-lock]')).toBeTruthy();
    fireEvent.click(container.querySelector('[data-lock]')!);
    expect(container.querySelector('[data-home]')).toBeTruthy();
    expect(container.querySelectorAll('.pp-dock [data-app-icon]').length).toBe(4);
    expect(container.querySelectorAll('.pp-grid [data-app-icon]').length).toBe(4);
  });

  it('Entrée déverrouille, Échap ferme (démonté, aucune pastille sans appel)', async () => {
    const { container } = render(<PhoneHost />);
    send('phone:open', mockOpen());
    fireEvent.keyDown(window, { key: 'Enter' });
    expect(phone.get().screen).toBe('home');
    fireEvent.keyDown(window, { key: 'Escape' });
    await waitFor(() => expect(phone.get().open).toBe(false));
    expect(container.querySelector('[data-phone]')).toBeNull();
    expect(container.querySelector('[data-pill]')).toBeNull();
  });

  it('pastilles : SMS non lus et appels manqués, remises à zéro à l’ouverture de l’appli', () => {
    const { container } = render(<PhoneHost />);
    send('phone:open', mockOpen({ badges: { messages: 3, telephone: 1 } }));
    act(() => unlock());
    const badges = [...container.querySelectorAll('[data-badge]')].map((b) => b.textContent);
    expect(badges.sort()).toEqual(['1', '3']);
    send('phone:message', { id: 1, from: '555-0123', to: '555-0142', kind: 'text', body: 'Salut', at: 1, silent: true, open: true });
    expect(phone.get().badges.messages).toBe(4);
    expect(container.querySelector('[data-banner="message"]')).toBeTruthy();
    act(() => openApp('messages'));
    expect(phone.get().badges.messages).toBeUndefined();
  });

  it('applis absentes retirées, les suivantes se tassent (dock à 3 sans appareil photo)', () => {
    const apps = ['telephone', 'messages', 'contacts', 'reglages'];
    expect(visible(DOCK, apps)).toEqual(['telephone', 'messages', 'reglages']);
    expect(visible(GRID, apps)).toEqual(['contacts']);
    const { container } = render(<PhoneHost />);
    send('phone:open', mockOpen({ apps }));
    act(() => unlock());
    expect(container.querySelector('.pp-dock')!.getAttribute('data-dock')).toBe('3');
  });

  it('RTL : dir="rtl" sur la page et sur le téléphone', () => {
    const { container } = render(<PhoneHost />);
    send('phone:open', mockOpen({ lang: 'ar', rtl: true }));
    expect(document.documentElement.dir).toBe('rtl');
    expect(container.querySelector('[data-phone]')!.getAttribute('dir')).toBe('rtl');
    act(() => unlock());
    expect(container.querySelector('[data-home]')).toBeTruthy();
  });

  it('appel entrant téléphone ouvert : appli Téléphone ; téléphone fermé : pastille', async () => {
    const { container } = render(<PhoneHost />);
    send('phone:open', mockOpen());
    send('phone:call', { id: 9, state: 'ring', from: '555-0187', silent: true, open: true });
    expect(phone.get().app).toBe('telephone');
    await waitFor(() => expect(container.querySelector('[data-call="incoming"]')).toBeTruthy());
    send('phone:close', {});
    expect(container.querySelector('[data-pill="ring"]')).toBeTruthy();
    send('phone:call', { id: 9, state: 'active', from: '555-0187', open: false });
    expect(container.querySelector('[data-pill="active"]')).toBeTruthy();
    send('phone:call', { id: 9, state: 'end', why: 'hangup', from: '555-0187', open: false });
    expect(container.querySelector('[data-pill]')).toBeNull();
  });

  it('Messages en mise en page compact : liste puis conversation', async () => {
    const { container } = render(<PhoneHost />);
    send('phone:open', mockOpen());
    act(() => { unlock(); openApp('messages'); });
    await waitFor(() => expect(container.querySelector('[data-thread="555-0187"]')).toBeTruthy());
    fireEvent.click(container.querySelector('[data-thread="555-0187"]')!);
    await waitFor(() => expect(container.textContent).toContain('Tu passes ce soir ?'));
  });

  it('message d’un script : pas de réponse possible', async () => {
    const { container } = render(<PhoneHost />);
    send('phone:open', mockOpen());
    act(() => { unlock(); openApp('messages', { to: 'Garage' }); });
    await waitFor(() => expect(container.textContent).toContain('msg_no_reply'));
    expect(container.querySelector('input[aria-label="msg.ph"]')).toBeNull();
  });
});

describe('pop_phone : modules', () => {
  it('t() : texte Lua d’abord, puis table partagée, puis anglais, puis clé', () => {
    const t = makePhoneT('xx', { 'app.telephone': 'Tél.', bank_sent: 'Virement de %s au %s' });
    expect(t('app.telephone')).toBe('Tél.');
    expect(t('bank_sent', '10 $', '555-0101')).toBe('Virement de 10 $ au 555-0101');
    expect(t('kit.back')).toBe('Back');
    expect(t('inconnue')).toBe('inconnue');
  });

  it('heure du jeu calculée depuis l’instantané (aucune requête)', () => {
    const c = { h: 23, m: 59, day: 31, month: 11, year: 2026, msPerMin: 2000 };
    const g = gameTime(c, 1000, 1000 + 2000 * 2 + 500);
    expect([g.h, g.m]).toEqual([0, 1]);
    expect(g.date.getFullYear()).toBe(2027);
    expect(g.nextIn).toBe(1500);
  });

  it('capacités des applis partagées', () => {
    expect(capsFor('messages', ['photos'])).toMatchObject({ groups: false, pins: false, attachPhoto: true, block: true });
    expect(capsFor('messages', [])!.attachPhoto).toBe(false);
    expect(capsFor('telephone', [])).toEqual({ voicemail: true, callControls: false });
    expect(capsFor('reglages', [])).toBeUndefined();
  });
});
