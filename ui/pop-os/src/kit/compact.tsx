import type { CSSProperties, ReactNode } from 'react';
import { useDark, useT } from './context';
import { palette } from './theme';

// Briques de la mise en page `compact` (téléphone, portrait ~390 px) : en-tête à grand titre, retour, groupes de lignes,
// barre d'onglets du bas, message bref. Les marges du haut et du bas suivent `--safe-top` / `--safe-bottom` posés par
// l'appareil (0 ailleurs).

export const SAFE_TOP = 'var(--safe-top, 0px)';
export const SAFE_BOTTOM = 'var(--safe-bottom, 0px)';
const BTN = { all: 'unset', cursor: 'pointer', boxSizing: 'border-box' } as const;

/** Chevron de retour (miroir en RTL). */
export function BackButton({ onClick, label }: { onClick: () => void; label?: string }) {
  const t = useT();
  return (
    <button type="button" onClick={onClick} aria-label={label ?? t('kit.back')} style={{ ...BTN, display: 'flex', alignItems: 'center', gap: 2, color: 'var(--accent)', fontSize: 17, height: 44, paddingInlineEnd: 8 }}>
      <svg aria-hidden="true" width="13" height="21" viewBox="0 0 13 21" style={{ transform: 'scaleX(var(--dir, 1))' }}><path d="M11 2L3 10.5 11 19" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" /></svg>
      <span style={{ marginInlineStart: 4 }}>{label ?? t('kit.back')}</span>
    </button>
  );
}

/** En-tête : barre de navigation (retour, actions) puis grand titre facultatif. */
export function CompactHeader({ title, large = true, onBack, backLabel, right, center }: { title?: ReactNode; large?: boolean; onBack?: () => void; backLabel?: string; right?: ReactNode; center?: ReactNode }) {
  return (
    <div data-compact-header="1" style={{ flexShrink: 0, paddingTop: SAFE_TOP }}>
      <div style={{ height: 44, display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '0 12px', position: 'relative' }}>
        <span style={{ minWidth: 60, display: 'flex' }}>{onBack && <BackButton onClick={onBack} label={backLabel} />}</span>
        {center ? <span style={{ position: 'absolute', insetInline: 90, display: 'flex', justifyContent: 'center' }}>{center}</span>
          : !large && title ? <span style={{ position: 'absolute', insetInline: 90, textAlign: 'center', fontSize: 17, fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', pointerEvents: 'none' }}>{title}</span> : null}
        <span style={{ minWidth: 60, display: 'flex', justifyContent: 'flex-end', alignItems: 'center', gap: 14 }}>{right}</span>
      </div>
      {large && title && <div style={{ padding: '0 18px 8px', fontSize: 32, fontWeight: 700, letterSpacing: '-0.02em' }}>{title}</div>}
    </div>
  );
}

/** Groupe de lignes arrondi (fond de cellule). */
export function Group({ children, header, footer, style }: { children?: ReactNode; header?: ReactNode; footer?: ReactNode; style?: CSSProperties }) {
  const c = palette(useDark());
  return (
    <div style={{ margin: '0 16px 22px', ...style }}>
      {header && <div style={{ fontSize: 13, color: c.sub, padding: '0 14px 6px', textTransform: 'uppercase' }}>{header}</div>}
      <div style={{ background: c.cell, borderRadius: 14, overflow: 'hidden' }}>{children}</div>
      {footer && <div style={{ fontSize: 13, color: c.sub, padding: '6px 14px 0' }}>{footer}</div>}
    </div>
  );
}

/** Ligne d'un groupe : titre, valeur ou contrôle, chevron si cliquable. */
export function Row({ title, value, control, onClick, last, danger, icon, sub }: { title: ReactNode; value?: ReactNode; control?: ReactNode; onClick?: () => void; last?: boolean; danger?: boolean; icon?: ReactNode; sub?: ReactNode }) {
  const c = palette(useDark());
  const body = (
    <>
      {icon}
      <span style={{ flexGrow: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 1 }}>
        <span style={{ fontSize: 17, color: danger ? '#ff3b30' : c.fg, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{title}</span>
        {sub && <span style={{ fontSize: 13, color: c.sub }}>{sub}</span>}
      </span>
      {value !== undefined && <span style={{ fontSize: 17, color: c.sub, flexShrink: 0 }}>{value}</span>}
      {control}
      {onClick && !control && <svg aria-hidden="true" width="8" height="14" viewBox="0 0 8 14" style={{ flexShrink: 0, opacity: 0.35, transform: 'scaleX(var(--dir, 1))' }}><path d="M1 1l6 6-6 6" fill="none" stroke={c.fg} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>}
    </>
  );
  const style: CSSProperties = { display: 'flex', alignItems: 'center', gap: 12, minHeight: 46, padding: '8px 16px', width: '100%', boxSizing: 'border-box', boxShadow: last ? 'none' : `inset 0 -1px 0 ${c.sep}`, color: c.fg };
  return onClick ? <button type="button" onClick={onClick} style={{ ...BTN, ...style }}>{body}</button> : <div style={style}>{body}</div>;
}

/** Barre d'onglets du bas (icône + libellé). */
interface TabsProps<T extends string> {
  tabs: Array<{ id: T; label: string; icon: ReactNode }>;
  value: T;
  onChange: (id: T) => void;
  /** Pastilles par onglet. */
  badge?: { [K in T]?: number };
}

export function BottomTabs<T extends string>({ tabs, value, onChange, badge }: TabsProps<T>) {
  const c = palette(useDark());
  return (
    <div role="tablist" data-tabbar="compact" style={{ flexShrink: 0, display: 'flex', paddingBottom: SAFE_BOTTOM, background: c.cell, boxShadow: `inset 0 1px 0 ${c.sep}` }}>
      {tabs.map((tab) => {
        const on = tab.id === value;
        const n = badge?.[tab.id] ?? 0;
        return (
          <button key={tab.id} type="button" role="tab" aria-selected={on} onClick={() => onChange(tab.id)} style={{ ...BTN, flex: 1, height: 52, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 3, color: on ? 'var(--accent)' : c.sub, fontSize: 10.5, fontWeight: 600, position: 'relative' }}>
            {tab.icon}
            <span>{tab.label}</span>
            {n > 0 && <span style={{ position: 'absolute', top: 4, insetInlineStart: '55%', minWidth: 18, height: 18, borderRadius: 9, padding: '0 5px', boxSizing: 'border-box', background: '#ff3b30', color: '#fff', fontSize: 11, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{n}</span>}
          </button>
        );
      })}
    </div>
  );
}

/** Message bref en bas de l'écran (statut). */
export function Toast({ text, bottom = 90 }: { text: string; bottom?: number }) {
  if (!text) return null;
  return (
    <div role="status" style={{ position: 'absolute', insetInline: 24, bottom, zIndex: 40, display: 'flex', justifyContent: 'center', pointerEvents: 'none' }}>
      <span style={{ maxWidth: '100%', padding: '10px 16px', borderRadius: 18, background: 'rgba(30,30,34,.92)', color: '#fff', fontSize: 14, fontWeight: 600, textAlign: 'center', boxShadow: '0 6px 20px rgba(0,0,0,.3)' }}>{text}</span>
    </div>
  );
}

/** Champ de recherche arrondi. */
export function SearchField({ value, onChange, label }: { value: string; onChange: (v: string) => void; label: string }) {
  const c = palette(useDark());
  return (
    <label style={{ margin: '0 16px 10px', height: 36, borderRadius: 10, background: c.fill, display: 'flex', alignItems: 'center', gap: 6, padding: '0 10px', color: c.sub }}>
      <svg aria-hidden="true" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round"><circle cx="11" cy="11" r="7" /><path d="M20 20l-4-4" /></svg>
      <input aria-label={label} placeholder={label} value={value} onChange={(e) => onChange(e.target.value)} style={{ all: 'unset', flexGrow: 1, fontSize: 17, color: c.fg, minWidth: 0 }} />
    </label>
  );
}

/** Avatar rond à initiales. */
export function Avatar({ text, bg, size }: { text: string; bg: string; size: number }) {
  return <span aria-hidden="true" style={{ width: size, height: size, borderRadius: size / 2, flexShrink: 0, background: bg, color: '#fff', fontSize: size * 0.4, fontWeight: 600, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{text}</span>;
}
