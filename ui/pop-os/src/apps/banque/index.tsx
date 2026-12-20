import { useCallback, useEffect, useState } from 'react';
import { Avatar, Button, CompactHeader, Field, Group, Row, Sheet, Toast, clock, gradOf, palette, useSettingsApi, whenOf, type AppProps, type NuiResult } from '../../kit';

// Banque (téléphone) : solde du compte `bank` du framework, virement vers un numéro, 20 derniers virements.

interface Item { id: number; peer: string; amount: number; dir: 'in' | 'out'; at: number }
interface GetRes extends NuiResult { balance?: number; items?: Item[] }
interface SendRes extends NuiResult { balance?: number; item?: Item; wait?: number }

const PHONE = /^\d{3}-\d{4}$/;

/** Montant dans la langue (séparateurs) suivi du symbole du serveur. */
export function money(n: number, lang: string, currency: string): string {
  let s: string;
  try { s = new Intl.NumberFormat(lang, { maximumFractionDigits: 0 }).format(n); } catch { s = String(n); }
  return `${s} ${currency}`;
}

/** Numéro tapé : chiffres seulement, tiret ajouté après le 3e. */
export function typedNumber(v: string): string {
  const d = v.replace(/\D/g, '').slice(0, 7);
  return d.length > 3 ? `${d.slice(0, 3)}-${d.slice(3)}` : d;
}

export default function App({ t, dark, nui, data }: AppProps) {
  const c = palette(dark);
  const lang = useSettingsApi().lang;
  const currency = (data as { currency?: string } | undefined)?.currency ?? '$';
  const [balance, setBalance] = useState<number | null>(null);
  const [items, setItems] = useState<Item[]>([]);
  const [to, setTo] = useState('');
  const [amount, setAmount] = useState('');
  const [confirm, setConfirm] = useState(false);
  const [busy, setBusy] = useState(false);
  const [toast, setToast] = useState('');
  const flash = useCallback((s: string) => { setToast(s); setTimeout(() => setToast(''), 2600); }, []);
  const err = useCallback((r: NuiResult) => flash(r.err ? t(r.err, (r as SendRes).wait ?? '') : t('err_unavailable')), [flash, t]);

  useEffect(() => {
    let live = true;
    void nui.call<GetRes>('bank:get').then((r) => {
      if (!live) return;
      if (r.ok) { setBalance(r.balance ?? 0); setItems(r.items ?? []); } else err(r);
    });
    return () => { live = false; };
  }, [nui, err]);

  const value = Number(amount);
  const valid = PHONE.test(to) && Number.isInteger(value) && value > 0;
  const send = async () => {
    setConfirm(false);
    if (!valid || busy) return;
    setBusy(true);
    const r = await nui.call<SendRes>('bank:transfer', { to, amount: value });
    setBusy(false);
    if (!r.ok) { err(r); return; }
    setBalance(r.balance ?? balance);
    if (r.item) setItems((l) => [r.item!, ...l].slice(0, 20));
    flash(t('bank_sent', money(value, lang, currency), to));
    setTo(''); setAmount('');
  };

  return (
    <div data-app="banque" style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', background: c.bg, color: c.fg }}>
      <CompactHeader title={t('app_banque')} />
      <div className="scroll" style={{ flexGrow: 1, overflowY: 'auto', paddingBottom: 'calc(var(--safe-bottom, 0px) + 20px)' }}>
        <div style={{ margin: '4px 16px 22px', borderRadius: 22, padding: '20px 20px 22px', background: dark ? 'linear-gradient(150deg,#1f2a44,#141a2b)' : 'linear-gradient(150deg,#2d4b85,#1d3160)', color: '#fff' }}>
          <span style={{ fontSize: 14, opacity: 0.75 }}>{t('bank_balance')}</span>
          <div data-balance="1" style={{ fontSize: 36, fontWeight: 700, marginTop: 4, letterSpacing: '-0.02em', fontVariantNumeric: 'tabular-nums' }}>{balance === null ? '...' : money(balance, lang, currency)}</div>
        </div>
        <Group header={t('bank_transfer')}>
          <div style={{ padding: 12, display: 'flex', flexDirection: 'column', gap: 10 }}>
            <Field value={to} onChange={(v) => setTo(typedNumber(v))} label={t('bank_to')} placeholder={t('bank_to')} inputMode="numeric" maxLength={8} />
            <Field value={amount} onChange={(v) => setAmount(v.replace(/\D/g, '').slice(0, 7))} label={t('bank_amount')} placeholder={t('bank_amount')} inputMode="numeric" onEnter={() => valid && setConfirm(true)} />
            <Button disabled={!valid || busy} onClick={() => setConfirm(true)} style={{ width: '100%' }}>{t('bank_send')}</Button>
          </div>
        </Group>
        <Group header={t('bank_history')}>
          {items.length === 0 && <Row title={<span style={{ color: c.sub }}>{t('bank_empty')}</span>} last />}
          {items.map((it, i) => (
            <Row key={it.id} last={i === items.length - 1} icon={<Avatar text={it.dir === 'in' ? '+' : '-'} bg={gradOf(it.peer)} size={34} />}
              title={it.peer} sub={`${whenOf(it.at, t, lang)} ${clock(it.at)}`}
              value={<span style={{ color: it.dir === 'in' ? '#34c759' : c.fg, fontVariantNumeric: 'tabular-nums' }}>{`${it.dir === 'in' ? '+' : '-'}${money(it.amount, lang, currency)}`}</span>} />
          ))}
        </Group>
      </div>
      <Sheet open={confirm} onClose={() => setConfirm(false)} title={t('bank_transfer')}>
        <p style={{ margin: '0 0 18px', fontSize: 16 }}>{t('bank_confirm', money(value || 0, lang, currency), to)}</p>
        <div style={{ display: 'flex', gap: 10 }}>
          <Button kind="plain" onClick={() => setConfirm(false)} style={{ flex: 1 }}>{t('cancel')}</Button>
          <Button onClick={() => void send()} style={{ flex: 1 }}>{t('confirm')}</Button>
        </div>
      </Sheet>
      <Toast text={toast} />
    </div>
  );
}
