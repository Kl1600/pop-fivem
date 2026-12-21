/* pop_admin : menu liste façon GTA, piloté au clavier depuis Lua (messages "nav"). */
const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'pop_admin';
const $ = (s) => document.querySelector(s);
let MAX_ROWS = 10;

function post(name, data = {}) {
    return fetch(`https://${RES}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data),
    }).then(r => r.json()).catch(() => ({}));
}

const S = {
    open: false,
    cfg: { keys: {}, weathers: [], pedModels: [], quickVehicles: [] },
    players: [], items: [], jobs: [], vehicles: [], chars: [], logs: [],
    tw: { hour: 12, minute: 0, frozen: false, weather: 'EXTRASUNNY', blackout: false },
    self: {},
    perms: {}, style: 'list', roles: null, rmembers: {}, rdraft: {},
    // v2
    dash: null, duty: true, reports: [], reportsHistory: [], reportOpenCount: 0, report: null,
    sanctionsFound: [], sanctionsQuery: '', sanctionsHist: null, teleports: [], tpCanManage: false, discord: [],
};
S.cfg.dashRefresh = 10; S.cfg.banDurations = [0, 60, 1440, 10080, 43200]; S.cfg.reportMaxLength = 250;
const can = (p) => S.perms[p] === true;
window.AdminState = S;
window.AdminCan = can;

const sel = {};    // index des listes ←→, par clé
const vals = {};   // valeurs saisies, par clé
let stack = [];    // pile de menus : { id, args, index }
let confirmKey = null;
let input = null;  // saisie en cours

const pad = (n) => String(n).padStart(2, '0');
const money = (n) => `${n > 0 ? '+' : ''}${n} $`;

/* Dates en secondes Unix → « jj/mm hh:mm ». Durées de ban en minutes → « Permanent », « 3 h », « 1 j ». */
function fmtDate(ts) {
    if (!ts) return '';
    const d = new Date(Number(ts) * 1000);
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
function fmtTime(ts) {
    if (!ts) return '';
    const d = new Date(Number(ts) * 1000);
    return `${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
function durLabel(m) {
    m = Number(m) || 0;
    if (m <= 0) return T('dur_perm');
    if (m % 1440 === 0) return T('dur_days', m / 1440);
    if (m % 60 === 0) return T('dur_hours', m / 60);
    return T('dur_minutes', m);
}
// Getters : le texte suit la langue reçue après le chargement de la page.
const TYPE_LABEL = { get warn() { return T('ui_type_warn'); }, get kick() { return T('ui_type_kick'); }, get ban() { return T('ui_type_ban'); } };
function sanctionLabel(s) { return s.type === 'ban' ? `${TYPE_LABEL.ban} · ${durLabel(s.minutes)}` : (TYPE_LABEL[s.type] || s.type); }
function sanctionStatus(s) {
    if (s.type !== 'ban') return '';
    if (s.revoked) return T('ui_status_revoked', s.revokedBy || '?', fmtDate(s.revokedAt));
    return s.active ? T('ui_status_active') : T('ui_status_expired');
}
const countsText = (c) => T('ui_counts', c.warns || 0, c.kicks || 0, c.bans || 0);
const discordLabel = (key) => T(`discord_cat_${key}`);
const loading = () => ({ type: 'button', label: T('ui_loading'), disabled: true });

/* ============== ANCIENNES POSITIONS LOCALES (import unique vers les téléportations partagées) ============== */
function loadPersonas() { try { const a = JSON.parse(localStorage.getItem('tab_admin_personas') || '[]'); return Array.isArray(a) ? a : []; } catch (e) { return []; } }
function importPersonas() {
    const fin = (n) => typeof n === 'number' && isFinite(n);
    const list = loadPersonas()
        .filter(p => p && typeof p.label === 'string' && fin(p.x) && fin(p.y) && fin(p.z))
        .slice(0, 50)
        .map(p => ({ label: p.label.slice(0, 40), x: p.x, y: p.y, z: p.z, h: fin(p.h) ? p.h : 0 }));
    if (list.length) post('tpImport', { list });
    try { localStorage.removeItem('tab_admin_personas'); } catch (e) {}
    render();
}

/* ============== HELPERS D'ITEMS ============== */
const ICONS = {
    self: '<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4 4-6 8-6s8 2 8 6"/>',
    players: '<circle cx="9" cy="8" r="3.5"/><path d="M2 20c0-3.5 3-5.5 7-5.5s7 2 7 5.5"/><path d="M16 4.5a3.5 3.5 0 010 7"/><path d="M18 14.6c2.4.6 4 2.4 4 5.4"/>',
    vehicles: '<path d="M3 13l2-5h14l2 5v5H3z"/><circle cx="7.5" cy="18" r="1.5"/><circle cx="16.5" cy="18" r="1.5"/>',
    items: '<path d="M3 7l9-4 9 4-9 4z"/><path d="M3 7v10l9 4 9-4V7"/><path d="M12 11v10"/>',
    jobs: '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M8 7V5a2 2 0 012-2h4a2 2 0 012 2v2"/>',
    world: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3a14 14 0 010 18"/><path d="M12 3a14 14 0 000 18"/>',
    chars: '<circle cx="12" cy="8" r="4"/><path d="M6 21v-2a6 6 0 0112 0v2"/><path d="M19 3l2 2-2 2"/>',
    tools: '<path d="M14.7 6.3a4 4 0 00-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 005.4-5.4l-2.6 2.6-2.4-.6-.6-2.4z"/>',
    roles: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M9 12l2 2 4-4"/>',
    lock: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 018 0v4"/>',
    dash: '<rect x="3" y="3" width="7" height="9" rx="1.5"/><rect x="14" y="3" width="7" height="5" rx="1.5"/><rect x="14" y="12" width="7" height="9" rx="1.5"/><rect x="3" y="16" width="7" height="5" rx="1.5"/>',
    reports: '<path d="M4 5h16v11H9l-5 4z"/><path d="M8 9h8"/><path d="M8 12h5"/>',
    sanctions: '<path d="M12 3l9 16H3z"/><path d="M12 10v4"/><path d="M12 17h.01"/>',
    teleports: '<path d="M12 21s-7-6.2-7-11a7 7 0 0114 0c0 4.8-7 11-7 11z"/><circle cx="12" cy="10" r="2.5"/>',
};
const iconHtml = (name) => ICONS[name]
    ? `<span class="m-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name]}</svg></span>`
    : '';
const btn = (label, action, o = {}) => Object.assign({ type: 'button', label, action }, o);
const sub = (label, to, args, o = {}) => Object.assign({ type: 'sub', label, to, args }, o);
const sep = (label) => ({ type: 'sep', label });
const toggle = (label, checked, action, o = {}) => Object.assign({ type: 'toggle', label, checked: !!checked, action }, o);
const list = (label, key, options, o = {}) => Object.assign({ type: 'list', label, key, options }, o);
const field = (label, key, o = {}) => Object.assign({ type: 'input', label, key }, o);

function listIndex(key, options, def = 0) {
    if (!options.length) return 0;
    let i = sel[key];
    if (i === undefined) i = def;
    return Math.max(0, Math.min(options.length - 1, i));
}
function listValue(key, options, def = 0) {
    const o = options[listIndex(key, options, def)];
    return o === undefined ? undefined : (Array.isArray(o) ? o[1] : o);
}
const optLabel = (o) => (Array.isArray(o) ? o[0] : String(o));

const QTY = [1, 5, 10, 25, 50, 100];
const SPEEDS = () => [[T('ui_speed_default'), 0], ...[60, 100, 150, 200, 250, 300, 400, 500, 750, 1000].map(v => [v + ' km/h', v])];
const accounts = () => [[T('ui_acc_cash'), 'money'], [T('ui_acc_bank'), 'bank'], [T('ui_acc_black'), 'black_money']];
const GROUPS = ['user', 'mod', 'admin', 'superadmin'];
const styles = () => [[T('ui_style_list'), 'list'], [T('ui_style_big'), 'big']];
let DURATIONS = [];
function buildDurations() { DURATIONS = (S.cfg.banDurations || []).map(m => [durLabel(m), Number(m) || 0]); }
buildDurations();
window.AdminDurations = () => DURATIONS;

const findPlayer = (id) => S.players.find(p => p.id === id);
const roleById = (id) => S.roles && S.roles.roles.find(r => r.id === id);
// Permissions en cours de modification (mode Petit), par rôle, jusqu'à l'enregistrement.
function draftOf(r) { if (!S.rdraft[r.id]) S.rdraft[r.id] = new Set(r.perms); return S.rdraft[r.id]; }
function saveRole(r) {
    const level = parseInt(vals[`rl_level_${r.id}`], 10);
    post('rolesSave', { id: r.id, label: (vals[`rl_name_${r.id}`] || r.label).trim(), level: isNaN(level) ? r.level : level, perms: Array.from(draftOf(r)) });
}
const findJob = (name) => S.jobs.find(j => j.name === name);

/* ============== DÉFINITION DES MENUS ============== */
const MENUS = {
    root: () => ({
        title: T('ui_admin'), sub: T('ui_main_menu'),
        items: [
            can('dashboard') && (S.style === 'big'
                ? btn(T('ui_dashboard'), () => openPanel('dash'), { icon: 'dash', right: '›', desc: T('ui_dashboard_desc') })
                : sub(T('ui_dashboard'), 'dash', null, { icon: 'dash', right: S.dash ? T('ui_n_on_duty', S.dash.staffOnDuty) : '', desc: T('ui_dashboard_desc'), onEnter: () => post('dashRequest') })),
            can('self') && sub(T('ui_self'), 'self', null, { icon: 'self', right: (S.self && S.self.godmode) ? T('ui_godmode_active') : '', desc: T('ui_self_desc') }),
            can('players.view') && sub(T('ui_players'), 'players', null, { icon: 'players', right: String(S.players.length), desc: T('ui_players_desc'), onEnter: () => post('requestPlayers') }),
            can('reports.view') && (S.style === 'big'
                ? btn(T('ui_reports'), () => openPanel('reports'), { icon: 'reports', right: S.reportOpenCount > 0 ? `${S.reportOpenCount}  ›` : '›', desc: T('ui_reports_desc') })
                : sub(T('ui_reports'), 'reports', null, { icon: 'reports', right: S.reportOpenCount > 0 ? String(S.reportOpenCount) : '', desc: T('ui_reports_desc'), onEnter: () => post('reportsRequest', { scope: 'open' }) })),
            can('sanctions.view') && (S.style === 'big'
                ? btn(T('ui_sanctions'), () => openPanel('sanctions'), { icon: 'sanctions', right: '›', desc: T('ui_sanctions_desc') })
                : sub(T('ui_sanctions'), 'sanctions', null, { icon: 'sanctions', desc: T('ui_sanctions_desc'), onEnter: () => { vals.sc_q = ''; S.sanctionsQuery = ''; post('sanctionsSearch', { query: '' }); } })),
            can('teleports.use') && (S.style === 'big'
                ? btn(T('ui_teleports'), () => openPanel('teleports'), { icon: 'teleports', right: '›', desc: T('ui_teleports_desc') })
                : sub(T('ui_teleports'), 'teleports', null, { icon: 'teleports', desc: T('ui_teleports_desc'), onEnter: () => post('tpRequest') })),
            can('vehicles') && sub(T('ui_vehicles'), 'vehicles', null, { icon: 'vehicles', desc: T('ui_vehicles_desc') }),
            can('players.items') && sub(T('ui_items'), 'items', null, { icon: 'items', desc: T('ui_items_desc'), onEnter: () => post('requestItems') }),
            can('jobs.manage') && sub(T('ui_jobs'), 'jobs', null, { icon: 'jobs', desc: T('ui_jobs_desc'), onEnter: () => post('requestJobs') }),
            can('world') && sub(T('ui_world'), 'world', null, { icon: 'world', right: S.tw ? `${pad(S.tw.hour)}:${pad(S.tw.minute)} · ${S.tw.weather}` : '', desc: T('ui_world_desc') }),
            can('chars') && sub(T('ui_chars'), 'chars', null, { icon: 'chars', desc: T('ui_chars_desc'), onEnter: () => post('charRequest') }),
            can('roles.view') && (S.style === 'big'
                ? btn(T('ui_roles'), () => openRoles(), { icon: 'roles', right: '›', desc: T('ui_roles_desc') })
                : sub(T('ui_roles'), 'roles', null, { icon: 'roles', desc: T('ui_roles_desc'), onEnter: () => post('rolesData') })),
            sub(T('ui_tools'), 'tools', null, { icon: 'tools', desc: T('ui_tools_desc') }),
        ].filter(Boolean),
    }),

    self: () => {
        const q = (id) => () => post('quickAction', { id });
        return {
            title: T('ui_self'), sub: T('ui_self_sub'),
            items: [
                toggle(T('ui_on_duty'), S.duty, () => post('dutySet', { state: !S.duty }), { desc: T('ui_on_duty_desc') }),
                toggle(T('ui_noclip'), S.self.noclip, q('noclip'),{ desc: T('ui_noclip_desc', S.cfg.keys.noclip || 'F7') }),
                toggle(T('ui_godmode'), S.self.godmode, q('godmode')),
                toggle(T('ui_invisible'), S.self.invisible, q('invisible')),
                toggle(T('ui_show_names'), S.self.shownames, q('shownames')),
                btn(T('ui_spec_mode'), q('spec'), { desc: T('ui_spec_desc', S.cfg.keys.spec || 'F') }),
                sep(T('ui_care')),
                btn(T('ui_heal_self'), q('heal')),
                btn(T('ui_revive_self'), q('revive')),
                sep(T('ui_movement')),
                btn(T('ui_tp_waypoint'), q('tpm')),
                btn(T('ui_copy_coords'), q('copycoords'), { desc: T('ui_copy_coords_desc') }),
                btn(T('ui_clear_area'), q('cleararea')),
            ],
        };
    },

    players: () => {
        const items = [btn(T('ui_refresh_list'), () => post('requestPlayers'))];
        const sorted = [...S.players].sort((a, b) => a.id - b.id);
        if (!sorted.length) items.push({ type: 'button', label: T('ui_no_player'), disabled: true });
        sorted.forEach(p => items.push(sub(`[${p.id}] ${p.name}`, 'player', { id: p.id, name: p.name }, {
            right: p.jobLabel || p.job || '',
            desc: `${p.jobLabel || p.job || ''} ${p.grade ? '· ' + p.grade : ''} · ${T('ui_group_n', p.group || 'user')}`,
        })));
        return { title: T('ui_players'), sub: T('ui_n_connected', S.players.length), items };
    },

    player: (a) => {
        const p = findPlayer(a.id) || { id: a.id, name: a.name || T('player_n', a.id) };
        const act = (action, extra = {}) => () => post('playerAction', Object.assign({ action, target: p.id }, extra));
        return {
            title: p.name, sub: `ID ${p.id}${p.jobLabel ? ' · ' + p.jobLabel : ''}`,
            items: [
                btn(T('ui_goto'), act('goto')),
                btn(T('ui_bring'), act('bring')),
                btn(T('ui_spectate'), act('spectate'), { desc: T('ui_spectate_desc') }),
                btn(T('target_freeze'), act('freeze')),
                btn(T('target_unfreeze'), act('unfreeze')),
                btn(T('target_heal'), act('heal')),
                btn(T('target_revive'), act('revive')),
                btn(T('ui_kill'), act('kill'), { confirm: true, danger: true }),
                can('players.warn') && sub(T('ui_warn'), 'warn', { id: p.id, name: p.name }, { onEnter: () => { vals.warn_reason = ''; } }),
                sub(T('ui_kick'), 'kick', { id: p.id, name: p.name }, { danger: true, onEnter: () => { vals.kick_reason = ''; } }),
                sub(T('ui_ban'), 'ban', { id: p.id, name: p.name }, { danger: true }),
                can('sanctions.view') && (S.style === 'big'
                    ? btn(T('ui_sanctions'), () => openPanel('sanctions', { target: p.id }), { right: '›' })
                    : sub(T('ui_sanctions'), 'sanctionsPlayer', { target: p.id, name: p.name }, { onEnter: () => { S.sanctionsHist = null; post('sanctionsPlayer', { target: p.id }); } })),
                sep(T('ui_manage')),
                sub(T('ui_money'), 'money', { id: p.id, name: p.name }),
                sub(T('ui_job'), 'pjob', { id: p.id, name: p.name }, { right: p.jobLabel || '' }),
                list(T('ui_group'), `grp_${p.id}`, GROUPS, {
                    def: Math.max(0, GROUPS.indexOf(p.group || 'user')),
                    desc: T('ui_list_hint'),
                    action: () => post('playerAction', { action: 'setgroup', target: p.id, group: listValue(`grp_${p.id}`, GROUPS, Math.max(0, GROUPS.indexOf(p.group || 'user'))) }),
                }),
                sub(T('ui_give_item'), 'items', { target: p.id, name: p.name }, { onEnter: () => post('requestItems') }),
                can('roles.assign') && sub(T('ui_staff_role'), 'prole', { id: p.id, name: p.name }, { onEnter: () => post('rolesData') }),
            ].filter(Boolean),
        };
    },

    /* ---- Gestion des rôles, version liste (mode Petit) ---- */
    roles: () => {
        const R = S.roles;
        if (!R) return { title: T('ui_roles'), sub: T('ui_loading'), items: [loading()] };
        const items = [];
        if (R.canManage) items.push(sub(T('ui_role_create'), 'roleNew', null, { right: '＋', onEnter: () => { vals.rn_name = ''; vals.rn_level = String(Math.max(0, Math.min(R.myLevel - 1, 1))); } }));
        items.push(sep(T('ui_hierarchy')));
        R.roles.forEach(r => items.push(sub(r.label, 'role', { id: r.id }, {
            icon: r.editable ? null : 'lock', right: T('ui_lvl_short', r.level),
            desc: r.editable ? T('ui_role_desc', r.count, r.members) : T('ui_role_readonly'),
            onEnter: () => { vals[`rl_name_${r.id}`] = r.label; vals[`rl_level_${r.id}`] = String(r.level); delete S.rdraft[r.id]; },
        })));
        return { title: T('ui_roles'), sub: T('ui_your_level', R.myLevel >= 1000 ? T('ui_full_access') : R.myLevel), items };
    },

    role: (a) => {
        const r = roleById(a.id);
        if (!r) return { title: T('ui_role'), sub: T('ui_not_found'), items: [] };
        const R = S.roles, edit = r.editable && R.canManage;
        const d = draftOf(r);
        const items = [
            sub(T('ui_permissions'), 'rolePerms', { id: r.id }, { right: `${d.size} / ${R.permissions.length}`, desc: edit ? T('ui_perms_edit_desc') : T('ui_perms_view_desc') }),
            sub(T('ui_members'), 'roleMembers', { id: r.id }, { right: String(r.members), onEnter: () => post('rolesMembers', { id: r.id }) }),
        ];
        if (edit) {
            items.push(sep(T('ui_edit')));
            items.push(field(T('ui_name'), `rl_name_${r.id}`, { placeholder: r.label }));
            items.push(field(T('ui_level'), `rl_level_${r.id}`, { numeric: true, desc: T('ui_level_below', R.myLevel >= 1000 ? T('ui_full_access') : R.myLevel) }));
            items.push(btn(T('ui_save'), () => saveRole(r), { desc: T('ui_save_role_desc') }));
            items.push(btn(T('ui_role_delete'), () => { post('rolesDelete', { id: r.id }); back(); }, { confirm: true, danger: true }));
        } else {
            items.push({ type: 'button', label: T('ui_role_locked'), disabled: true });
        }
        return { title: r.label, sub: T('ui_level_n', r.level), items };
    },

    rolePerms: (a) => {
        const r = roleById(a.id);
        if (!r) return { title: T('ui_permissions'), sub: '', items: [] };
        const R = S.roles, edit = r.editable && R.canManage, d = draftOf(r);
        const items = R.permissions.map(p => {
            const mine = R.mine[p.key] === true;
            return toggle(p.label, d.has(p.key), () => { if (d.has(p.key)) d.delete(p.key); else d.add(p.key); }, {
                disabled: !edit || !mine, desc: !edit ? T('ui_readonly') : (mine ? p.key : T('ui_perm_not_mine')),
            });
        });
        if (edit) items.push(btn(T('ui_save'), () => { saveRole(r); back(); }));
        return { title: T('ui_permissions'), sub: `${r.label} · ${d.size} / ${R.permissions.length}`, items };
    },

    roleMembers: (a) => {
        const r = roleById(a.id);
        if (!r) return { title: T('ui_members'), sub: '', items: [] };
        const R = S.roles, list = S.rmembers[r.id];
        const items = [];
        if (R.canAssign && r.editable) items.push(sub(T('ui_add_player'), 'roleAdd', { id: r.id }, { right: '＋', onEnter: () => post('requestPlayers') }));
        if (!list) items.push(loading());
        else if (!list.length) items.push({ type: 'button', label: T('ui_no_member'), disabled: true, desc: T('ui_no_member_desc') });
        else list.forEach(m => items.push(btn(m.name, () => { post('rolesAssign', { ident: m.ident, role: 0 }); setTimeout(() => post('rolesMembers', { id: r.id }), 300); }, {
            right: m.online ? `ID ${m.online}` : T('ui_offline'), confirm: true, danger: true,
            disabled: !(R.canAssign && r.editable), desc: T('ui_member_remove_desc'),
        })));
        return { title: T('ui_members'), sub: r.label, items };
    },

    roleAdd: (a) => {
        const r = roleById(a.id);
        const items = S.players.map(p => btn(`[${p.id}] ${p.name}`, () => {
            post('rolesAssign', { target: p.id, role: a.id });
            setTimeout(() => post('rolesMembers', { id: a.id }), 300);
            back();
        }, { right: p.jobLabel || '' }));
        if (!items.length) items.push({ type: 'button', label: T('ui_no_player'), disabled: true });
        return { title: T('ui_role_add'), sub: r ? r.label : '', items };
    },

    roleNew: () => {
        const R = S.roles || { myLevel: 0 };
        return {
            title: T('ui_role_create'), sub: T('ui_level_max', R.myLevel >= 1000 ? T('ui_unlimited') : R.myLevel - 1),
            items: [
                field(T('ui_name'), 'rn_name', { placeholder: T('ui_role_name_ph') }),
                field(T('ui_level'), 'rn_level', { numeric: true }),
                btn(T('ui_create'), () => {
                    const label = (vals.rn_name || '').trim();
                    if (!label) return;
                    post('rolesSave', { label, level: parseInt(vals.rn_level, 10) || 0, perms: ['menu'] });
                    back();
                }, { desc: T('ui_role_new_desc') }),
            ],
        };
    },

    prole: (a) => {
        const roles = (S.roles && S.roles.roles) || [];
        const items = [btn(T('ui_no_role'), () => post('rolesAssign', { target: a.id, role: 0 }), { confirm: true, danger: true })];
        roles.forEach(r => items.push(btn(r.label, () => post('rolesAssign', { target: a.id, role: r.id }), {
            right: T('ui_lvl_short', r.level), disabled: !r.editable, desc: r.editable ? T('ui_n_perms', r.count) : T('ui_role_above'),
        })));
        return { title: T('ui_staff_role'), sub: a.name, items };
    },

    ban: (a) => ({
        title: T('ui_ban'), sub: a.name,
        items: [
            field(T('ui_reason'), 'ban_reason', { max: 120 }),
            list(T('ui_duration'), 'ban_dur', DURATIONS),
            btn(T('ui_ban_confirm'), () => post('playerAction', {
                action: 'ban', target: a.id,
                reason: vals.ban_reason || '', minutes: listValue('ban_dur', DURATIONS),
            }), { confirm: true, danger: true }),
        ],
    }),

    warn: (a) => ({
        title: T('ui_warn'), sub: a.name,
        items: [
            field(T('ui_reason'), 'warn_reason', { max: 120 }),
            btn(T('ui_warn_send'), () => post('playerAction', { action: 'warn', target: a.id, reason: vals.warn_reason || '' }), { confirm: true }),
        ],
    }),

    kick: (a) => ({
        title: T('ui_kick'), sub: a.name,
        items: [
            field(T('ui_reason'), 'kick_reason', { max: 120 }),
            btn(T('ui_kick_confirm'), () => post('playerAction', { action: 'kick', target: a.id, reason: vals.kick_reason || '' }), { confirm: true, danger: true }),
        ],
    }),

    /* ---- v2 : tableau de bord (mode Petit) ---- */
    dash: () => {
        const d = S.dash;
        const items = [];
        if (!d) items.push(loading());
        else {
            const t = d.time || {};
            const res = d.resources || {};
            items.push(btn(T('ui_players_online'), null, { right: `${d.players} / ${d.maxPlayers}` }));
            items.push(btn(T('ui_staff_on_duty'), null, { right: `${d.staffOnDuty} / ${d.staffOnline}` }));
            const rep = { right: `${d.reportsOpen} · ${T('ui_reports_claimed', d.reportsClaimed)}` };
            items.push(can('reports.view')
                ? sub(T('ui_reports_open'), 'reports', null, Object.assign(rep, { onEnter: () => post('reportsRequest', { scope: 'open' }) }))
                : btn(T('ui_reports_open'), null, rep));
            items.push(btn(T('ui_sanctions_today'), null, { right: String(d.sanctionsToday) }));
            items.push(btn(T('ui_resources'), null, { right: `${res.started} / ${res.total}`, desc: T('ui_resources_started', res.started, res.total) }));
            items.push(btn(T('ui_game_time'), null, { right: `${pad(t.hour || 0)}:${pad(t.minute || 0)} · ${t.weather || ''}` }));
            items.push(btn(T('ui_server_time'), null, { right: d.serverTime || '' }));
        }
        items.push(sep(''));
        items.push(toggle(T('ui_on_duty'), S.duty, () => post('dutySet', { state: !S.duty }), { desc: T('ui_on_duty_desc') }));
        items.push(btn(T('ui_refresh'), () => post('dashRequest')));
        return { title: T('ui_dashboard'), sub: d ? d.serverTime : T('ui_loading'), items };
    },

    /* ---- v2 : reports (mode Petit) ---- */
    reports: () => {
        const items = [
            btn(T('ui_refresh'), () => post('reportsRequest', { scope: 'open' })),
            sub(T('ui_reports_history'), 'reportsHistory', null, { onEnter: () => post('reportsRequest', { scope: 'history' }) }),
            sep(T('ui_reports_tab_open', S.reports.length)),
        ];
        if (!S.reports.length) items.push({ type: 'button', label: T('ui_reports_none'), disabled: true });
        [...S.reports].sort((x, y) => x.id - y.id).forEach(r => items.push(sub(`#${r.id} ${r.name}`, 'report', { id: r.id }, {
            right: r.status === 'claimed' ? T('ui_report_taken', r.claimedBy || '?') : T('ui_report_free'),
            desc: r.preview || '',
            onEnter: () => { if (!S.report || S.report.id !== r.id) S.report = null; post('reportGet', { id: r.id }); },
        })));
        return { title: T('ui_reports'), sub: T('ui_reports_desc'), items };
    },

    reportsHistory: () => {
        const items = [sep(T('ui_reports_closed_list', S.reportsHistory.length))];
        S.reportsHistory.forEach(r => items.push(sub(`#${r.id} ${r.name}`, 'report', { id: r.id }, {
            right: fmtDate(r.closedAt), desc: r.preview || '',
            onEnter: () => { if (!S.report || S.report.id !== r.id) S.report = null; post('reportGet', { id: r.id }); },
        })));
        return { title: T('ui_reports_history'), sub: T('ui_reports'), items };
    },

    report: (a) => {
        const r = S.report && S.report.id === a.id ? S.report : null;
        if (!r) return { title: T('ui_report_title', a.id), sub: T('ui_loading'), items: [loading()] };
        const items = [sep(T('ui_report_conversation'))];
        (r.messages || []).forEach(msg => items.push(btn(T('ui_msg_line', msg.name, msg.text), null, {
            right: fmtTime(msg.at), desc: `${msg.text} · ${fmtDate(msg.at)}`,
        })));
        if (r.status === 'closed') {
            items.push(sep(''));
            items.push(btn(T('ui_report_closed_by', r.closedBy || '?', fmtDate(r.closedAt)), null));
        } else if (can('reports.manage')) {
            items.push(sep(T('ui_report_actions')));
            if (r.status === 'claimed' && !r.claimedByMe) items.push(btn(T('ui_report_takeover'), () => post('reportClaim', { id: r.id }), { confirm: true, right: r.claimedBy || '' }));
            else if (r.status !== 'claimed') items.push(btn(T('ui_report_claim'), () => post('reportClaim', { id: r.id })));
            const key = `rp_reply_${r.id}`;
            items.push(field(T('ui_report_reply'), key, {
                max: S.cfg.reportMaxLength,
                onSubmit: (v) => { if (v) post('reportReply', { id: r.id, text: v }); vals[key] = ''; },
            }));
            if (r.src && can('players.teleport')) {
                items.push(btn(T('ui_report_goto'), () => post('playerAction', { action: 'goto', target: r.src })));
                items.push(btn(T('ui_report_bring'), () => post('playerAction', { action: 'bring', target: r.src })));
            }
            items.push(btn(T('ui_report_close'), () => post('reportClose', { id: r.id }), { confirm: true, danger: true }));
        }
        return { title: T('ui_report_title', r.id), sub: `${r.name} · ${r.src ? 'ID ' + r.src : T('ui_offline')}`, items };
    },

    /* ---- v2 : sanctions (mode Petit) ---- */
    sanctions: () => {
        const list = S.sanctionsFound || [];
        const items = [field(T('ui_search'), 'sc_q', {
            placeholder: T('ui_search_hint'), max: 32,
            onSubmit: (v) => post('sanctionsSearch', { query: v }),
        })];
        items.push(sep(S.sanctionsQuery ? T('ui_results_for', S.sanctionsQuery) : T('ui_sanctioned_players', list.length)));
        if (!list.length) items.push({ type: 'button', label: T('ui_no_result'), disabled: true });
        list.forEach(p => items.push(sub(p.char ? `${p.name} · ${p.char}` : p.name, 'sanctionsPlayer', { target: p.license, name: p.name }, {
            right: countsText(p), danger: !!p.banned, desc: p.license,
            onEnter: () => { S.sanctionsHist = null; post('sanctionsPlayer', { target: p.license }); },
        })));
        return { title: T('ui_sanctions'), sub: T('ui_sanctions_desc'), items };
    },

    sanctionsPlayer: (a) => {
        const h = S.sanctionsHist;
        const match = h && (typeof a.target === 'number' ? h.online === a.target : h.license === a.target);
        if (!match) return { title: a.name || T('ui_sanctions'), sub: T('ui_loading'), items: [loading()] };
        const c = h.counts || {};
        const list = h.list || [];
        const items = [
            btn(TYPE_LABEL.warn, null, { right: String(c.warn || 0) }),
            btn(TYPE_LABEL.kick, null, { right: String(c.kick || 0) }),
            btn(TYPE_LABEL.ban, null, { right: String(c.ban || 0) }),
        ];
        if (h.banned && can('sanctions.unban')) {
            const active = list.find(s => s.id === h.banned);
            items.push(btn(T('ui_unban'), () => post('sanctionUnban', { id: h.banned }), {
                confirm: true, danger: true, disabled: !!active && active.canUnban === false,
            }));
        }
        if (h.online) {
            const who = { id: h.online, name: h.name };
            if (can('players.warn')) items.push(sub(T('ui_warn'), 'warn', who, { onEnter: () => { vals.warn_reason = ''; } }));
            if (can('players.kick')) items.push(sub(T('ui_kick'), 'kick', who, { danger: true, onEnter: () => { vals.kick_reason = ''; } }));
            if (can('players.ban')) items.push(sub(T('ui_ban'), 'ban', who, { danger: true }));
        }
        items.push(sep(T('ui_history_n', list.length)));
        list.forEach(s => {
            const st = sanctionStatus(s);
            items.push(sub(sanctionLabel(s), 'sanction', { id: s.id }, {
                right: fmtDate(s.createdAt), danger: !!s.active,
                desc: `${s.reason} · ${T('ui_by', s.author)}${st ? ' · ' + st : ''}`,
            }));
        });
        return { title: h.name || a.name || '?', sub: h.online ? `ID ${h.online} · ${h.license}` : h.license, items };
    },

    sanction: (a) => {
        const h = S.sanctionsHist;
        const s = h && (h.list || []).find(x => x.id === a.id);
        if (!s) return { title: T('ui_sanctions'), sub: '', items: [] };
        const info = (label, value) => btn(label, null, { right: value, desc: value });
        const items = [info(T('ui_type'), TYPE_LABEL[s.type] || s.type), info(T('ui_reason'), s.reason), info(T('ui_author'), s.author), info(T('ui_date'), fmtDate(s.createdAt))];
        if (s.type === 'ban') {
            items.push(info(T('ui_duration'), durLabel(s.minutes)));
            items.push(info(T('ui_end'), s.expiresAt ? fmtDate(s.expiresAt) : T('dur_perm')));
            items.push(info(T('ui_status'), sanctionStatus(s)));
            if (s.active && s.canUnban && can('sanctions.unban')) items.push(btn(T('ui_unban'), () => post('sanctionUnban', { id: s.id }), { confirm: true, danger: true }));
        }
        return { title: sanctionLabel(s), sub: `#${s.id} · ${h.name || ''}`, items };
    },

    /* ---- v2 : téléportations (mode Petit) ---- */
    teleports: () => {
        const items = [];
        if (S.tpCanManage) {
            items.push(field(T('ui_tp_save'), 'tp_label', {
                placeholder: T('ui_tp_name'), max: 40,
                onSubmit: (v) => { if (v) post('tpSave', { label: v }); vals.tp_label = ''; },
            }));
            const old = loadPersonas().length;
            if (old) items.push(btn(T('ui_tp_import', old), () => importPersonas()));
        }
        items.push(sep(T('ui_tp_count', S.teleports.length)));
        S.teleports.forEach(t => items.push(sub(t.label, 'teleport', { id: t.id }, {
            right: t.by || '', desc: T('ui_tp_by', t.by || '?', fmtDate(t.at)),
        })));
        return { title: T('ui_teleports'), sub: T('ui_teleports_desc'), items };
    },

    teleport: (a) => {
        const t = S.teleports.find(x => x.id === a.id);
        if (!t) return { title: T('ui_teleports'), sub: '', items: [] };
        const by = T('ui_tp_by', t.by || '?', fmtDate(t.at));
        return {
            title: t.label, sub: by,
            items: [
                btn(T('ui_tp_go'), () => post('tpGo', { id: t.id }), { desc: by }),
                S.tpCanManage && btn(T('ui_delete'), () => { post('tpDelete', { id: t.id }); back(); }, { confirm: true, danger: true }),
            ].filter(Boolean),
        };
    },

    /* ---- v2 : logs Discord ---- */
    discord: () => {
        const items = (S.discord || []).map(c => btn(discordLabel(c.key), c.configured ? () => post('discordTest', { category: c.key }) : null, {
            right: c.configured ? T('ui_discord_on') : T('ui_discord_off'),
            confirm: !!c.configured,
            desc: c.configured ? T('ui_discord_test') : T('ui_discord_desc'),
        }));
        if (!items.length) items.push(loading());
        return { title: T('ui_discord'), sub: T('ui_discord_desc'), items };
    },

    money: (a) => ({
        title: T('ui_money'), sub: a.name,
        items: [
            list(T('ui_account'), 'mn_acc', accounts()),
            field(T('ui_amount'), 'mn_amount', { numeric: true, desc: T('ui_amount_desc') }),
            btn(T('ui_validate'), () => {
                const amount = parseInt(vals.mn_amount, 10) || 0;
                if (!amount) return;
                post('playerAction', { action: 'money', target: a.id, account: listValue('mn_acc', accounts()), amount });
            }, { right: vals.mn_amount ? money(parseInt(vals.mn_amount, 10) || 0) : '' }),
        ],
    }),

    pjob: (a) => {
        const jobs = S.jobs.map(j => [j.label, j.name]);
        const jobName = listValue(`pj_job`, jobs);
        const grades = ((findJob(jobName) || {}).grades || []).map(g => [`${g.grade} · ${g.label}`, g.grade]);
        return {
            title: T('ui_job'), sub: a.name,
            items: [
                list(T('ui_job'), 'pj_job', jobs, { onChange: () => { sel.pj_grade = 0; } }),
                list(T('ui_grade'), 'pj_grade', grades.length ? grades : [['0', 0]]),
                btn(T('ui_set'), () => post('playerAction', {
                    action: 'setjob', target: a.id, job: jobName, grade: listValue('pj_grade', grades.length ? grades : [['0', 0]]),
                })),
            ],
        };
    },

    items: (a) => {
        a = a || {};
        const q = (vals.it_q || '').toLowerCase();
        const targets = [[T('ui_me'), null], ...S.players.map(p => [`[${p.id}] ${p.name}`, p.id])];
        const items = [field(T('ui_search'), 'it_q', { live: true })];
        items.push(list(T('ui_qty'), 'it_qty', QTY));
        if (!a.target) items.push(list(T('ui_target'), 'it_target', targets));
        items.push(sep(`${T('ui_items')}${q ? ' · ' + T('ui_quoted', vals.it_q) : ''}`));
        const filtered = S.items.filter(it => !q || (it.label || '').toLowerCase().includes(q) || (it.id || '').toLowerCase().includes(q));
        if (!S.items.length) items.push({ type: 'button', label: T('ui_items_missing'), disabled: true });
        filtered.forEach(it => items.push(btn(it.label || it.id, () => post('giveItem', {
            item: it.id, qty: listValue('it_qty', QTY),
            target: a.target || listValue('it_target', targets),
        }), { right: it.id })));
        return { title: T('ui_items'), sub: a.target ? T('ui_for_n', a.name) : T('ui_n_items', filtered.length), items };
    },

    vehicles: () => ({
        title: T('ui_vehicles'), sub: T('ui_manage'),
        items: [
            field(T('ui_model'), 'veh_model', { placeholder: 'adder' }),
            btn(T('ui_spawn'), () => post('quickAction', { id: 'spawnveh', model: (vals.veh_model || '').trim() || 'adder' })),
            btn(T('ui_fix_mine'), () => post('quickAction', { id: 'fix' })),
            sub(T('ui_speed'), 'vehspeed'),
            btn(T('ui_delete_mine'), () => post('quickAction', { id: 'dv' })),
            sub(T('ui_persist'), 'persist', null, { onEnter: () => post('requestVehicles') }),
            sep(T('ui_quick_spawn')),
            ...S.cfg.quickVehicles.map(m => btn(m, () => post('quickAction', { id: 'spawnveh', model: m }))),
        ],
    }),

    // Vitesse max du véhicule conduit : un clic = appliqué.
    vehspeed: () => ({
        title: T('ui_speed'), sub: T('ui_speed_apply'),
        items: SPEEDS().map(([label, kmh]) => btn(label, () => post('quickAction', { id: 'vehspeed', kmh }))),
    }),

    persist: () => {
        const items = [btn(T('ui_refresh'), () => post('requestVehicles'))];
        if (!S.vehicles.length) items.push({ type: 'button', label: T('ui_no_persist'), disabled: true });
        S.vehicles.forEach(v => items.push(sub(v.plate, 'persistveh', { plate: v.plate }, { right: v.model || '', desc: v.owner ? T('ui_owner', v.owner) : '' })));
        return { title: T('ui_persist_short'), sub: T('ui_n_vehicles', S.vehicles.length), items };
    },

    persistveh: (a) => {
        const v = S.vehicles.find(x => x.plate === a.plate) || { plate: a.plate };
        return {
            title: v.plate, sub: v.model || T('ui_vehicle'),
            items: [
                btn(T('ui_goto_vehicle'), () => post('vehicleAction', { do_: 'goto', plate: v.plate, x: v.x, y: v.y, z: v.z })),
                btn(T('ui_delete'), () => { post('vehicleAction', { do_: 'delete', plate: v.plate }); back(); }, { confirm: true, danger: true }),
            ],
        };
    },

    jobs: () => {
        const items = [sub(T('ui_job_create'), 'jobcreate')];
        items.push(sep(T('ui_n_jobs', S.jobs.length)));
        S.jobs.forEach(j => items.push(sub(j.label, 'job', { name: j.name }, { right: j.name })));
        return { title: T('ui_jobs'), sub: T('ui_jobs_manage'), items };
    },

    jobcreate: () => ({
        title: T('ui_job_create'), sub: T('ui_job_new'),
        items: [
            field(T('ui_tech_name'), 'jc_name', { placeholder: 'mecano' }),
            field(T('ui_label'), 'jc_label', { placeholder: T('ui_job_label_ph') }),
            btn(T('ui_create'), () => {
                if (!vals.jc_name) return;
                post('jobAction', { do_: 'create', name: vals.jc_name.trim(), label: (vals.jc_label || vals.jc_name).trim() });
            }),
        ],
    }),

    job: (a) => {
        const j = findJob(a.name) || { name: a.name, label: a.name, grades: [] };
        const grades = (j.grades || []).map(g => [`${g.grade} · ${g.label}`, g.grade]);
        const gopts = grades.length ? grades : [['0', 0]];
        return {
            title: j.label, sub: j.name,
            items: [
                list(T('ui_grade'), `jg_${j.name}`, gopts),
                btn(T('ui_job_set_self'), () => post('jobAction', { do_: 'setself', job: j.name, grade: listValue(`jg_${j.name}`, gopts) })),
                sub(T('ui_grade_add'), 'jobgrade', { name: j.name, label: j.label }),
                field(T('ui_society_money'), 'js_amount', { numeric: true, desc: T('ui_society_desc') }),
                btn(T('ui_society_apply'), () => {
                    const amount = parseInt(vals.js_amount, 10) || 0;
                    if (amount) post('jobAction', { do_: 'society', job: j.name, amount });
                }),
                btn(T('ui_job_delete'), () => { post('jobAction', { do_: 'delete', job: j.name }); back(); }, { confirm: true, danger: true }),
            ],
        };
    },

    jobgrade: (a) => ({
        title: T('ui_grade_new'), sub: a.label,
        items: [
            field(T('ui_level'), 'jg_level', { numeric: true, placeholder: '0' }),
            field(T('ui_tech_name'), 'jg_name', { placeholder: 'recrue' }),
            field(T('ui_label'), 'jg_label', { placeholder: T('grade_recruit') }),
            field(T('ui_salary'), 'jg_salary', { numeric: true, placeholder: '0' }),
            btn(T('ui_add'), () => {
                if (!vals.jg_name) return;
                post('jobAction', {
                    do_: 'addgrade', job: a.name, level: parseInt(vals.jg_level, 10) || 0,
                    gname: vals.jg_name.trim(), glabel: (vals.jg_label || vals.jg_name).trim(),
                    salary: parseInt(vals.jg_salary, 10) || 0,
                });
            }),
        ],
    }),

    world: () => {
        const hours = Array.from({ length: 24 }, (_, h) => [T('ui_hour_n', pad(h)), h]);
        const minutes = [0, 15, 30, 45].map(m => [pad(m), m]);
        const weathers = S.cfg.weathers.length ? S.cfg.weathers : ['EXTRASUNNY'];
        return {
            title: T('ui_world'), sub: `${pad(S.tw.hour)}:${pad(S.tw.minute)} · ${S.tw.weather}`,
            items: [
                list(T('ui_hour'), 'tw_h', hours, { def: S.tw.hour }),
                list(T('ui_minutes'), 'tw_m', minutes, { def: Math.floor(S.tw.minute / 15) }),
                btn(T('ui_time_apply'), () => post('setTime', {
                    hour: listValue('tw_h', hours, S.tw.hour), minute: listValue('tw_m', minutes, Math.floor(S.tw.minute / 15)), frozen: S.tw.frozen,
                })),
                toggle(T('ui_time_freeze'), S.tw.frozen, () => post('freezeTime', { frozen: !S.tw.frozen })),
                list(T('ui_weather'), 'tw_w', weathers, {
                    def: Math.max(0, weathers.indexOf(S.tw.weather)),
                    desc: T('ui_list_hint'),
                    action: () => post('setWeather', { weather: listValue('tw_w', weathers, Math.max(0, weathers.indexOf(S.tw.weather))) }),
                }),
                toggle(T('ui_blackout'), S.tw.blackout, () => post('setBlackout', { state: !S.tw.blackout })),
            ],
        };
    },

    chars: () => {
        const items = [
            field(T('ui_char_save'), 'ch_label', {
                placeholder: T('ui_char_name'),
                desc: T('ui_char_save_desc'),
                onSubmit: (v) => { if (v) { post('charSave', { label: v }); setTimeout(() => post('charRequest'), 600); } vals.ch_label = ''; },
            }),
            sub(T('ui_ped_models'), 'peds'),
            sep(T('ui_char_list', S.chars.length)),
        ];
        S.chars.forEach(c => items.push(sub(c.label || c.name || `#${c.id}`, 'char', { id: c.id, label: c.label || c.name })));
        return { title: T('ui_chars'), sub: T('ui_staff'), items };
    },

    char: (a) => ({
        title: a.label || T('ui_char'), sub: T('ui_char_sub'),
        items: [
            btn(T('ui_apply'), () => post('charLoad', { id: a.id })),
            btn(T('ui_delete'), () => { post('charDelete', { id: a.id }); back(); }, { confirm: true, danger: true }),
        ],
    }),

    peds: () => ({
        title: T('ui_models'), sub: T('ui_ped_apply'),
        items: S.cfg.pedModels.map(p => btn(p.label, () => post('persona', { do_: 'model', model: p.model, label: p.label }), { right: p.model })),
    }),

    tools: () => ({
        title: T('ui_tools'), sub: T('ui_editors'),
        items: [
            list(T('ui_menu_style'), 'style', styles(), {
                def: S.style === 'big' ? 1 : 0,
                desc: T('ui_menu_style_desc'),
                action: () => setStyle(listValue('style', styles(), S.style === 'big' ? 1 : 0)),
            }),
            can('tools') && btn(T('ui_mapzones'), () => post('openMapZones')),
            can('tools') && btn(T('ui_doors'), () => post('openDoorbuilder')),
            can('logs') && sub(T('ui_disco_logs'), 'logs', null, { onEnter: () => post('requestLogs') }),
            can('logs.discord') && sub(T('ui_discord'), 'discord', null, { onEnter: () => post('discordRequest') }),
        ].filter(Boolean),
    }),

    logs: () => {
        const items = [
            btn(T('ui_refresh'), () => post('requestLogs')),
            btn(T('ui_logs_clear'), () => post('clearLogs'), { confirm: true, danger: true }),
            sep(T('ui_n_entries', S.logs.length)),
        ];
        S.logs.forEach(l => items.push(btn(l.name || l.ident || '?', () => {
            if (l.x !== undefined) post('logGoto', { x: l.x, y: l.y, z: l.z });
        }, { right: l.category || '', desc: `${l.reason || ''}${l.x !== undefined ? ' · ' + T('ui_log_goto_hint') : ''}` })));
        return { title: T('ui_logs'), sub: T('ui_disconnections'), items };
    },
};

/* ============== GRAND PANNEAU (souris) ============== */
function renderSide() {
    const rootItems = MENUS.root().items;
    const active = stack[1] ? stack[1].id : null;
    $('#m-side').innerHTML = rootItems.map((it, i) =>
        `<button type="button" class="m-side-item${it.to && it.to === active ? ' on' : ''}" data-r="${i}">${iconHtml(it.icon)}<span>${esc(it.label)}</span></button>`).join('');
}
function setStyle(style) {
    S.style = style === 'big' ? 'big' : 'list';
    if (S.style !== 'big' && rolesOn()) { window.RolesUI.hide(); post('rolesOpen', { open: false }); }
    if (S.style !== 'big' && panelOn()) window.PanelUI.close();
    MAX_ROWS = S.style === 'big' ? 9 : 10;
    $('#menu').classList.toggle('big', S.style === 'big');
    post('setStyle', { style: S.style });
    render();
}
$('#m-side').addEventListener('click', (e) => {
    const b = e.target.closest('[data-r]');
    if (!b) return;
    const it = MENUS.root().items[Number(b.dataset.r)];
    if (!it) return;
    stack = [{ id: 'root', index: Number(b.dataset.r) }];
    confirmKey = null;
    if (it.type === 'sub') { if (it.onEnter) it.onEnter(); push(it.to, it.args); } else { activate(it, stack[0]); render(); }
});
$('#m-list').addEventListener('click', (e) => {
    if (S.style !== 'big') return;
    const row = e.target.closest('[data-i]');
    const c = current(); const m = build();
    if (!row || !c || !m) return;
    const i = Number(row.dataset.i), it = m.items[i];
    if (!selectable(it)) return;
    if (c.index !== i) confirmKey = null;
    c.index = i;
    if (it.type === 'list') {
        // Clic sur la flèche gauche ou droite d'une liste
        const lr = e.target.closest('.lr');
        if (lr) { nav(lr.textContent === '‹' ? 'left' : 'right'); return; }
    }
    activate(it, c);
});
$('#m-list').addEventListener('mouseover', (e) => {
    if (S.style !== 'big') return;
    const row = e.target.closest('[data-i]');
    if (!row) return;
    document.querySelectorAll('#m-list .m-row').forEach(r => r.classList.toggle('hov', r === row));
});
$('#m-back').addEventListener('click', () => back());
$('#m-close').addEventListener('click', () => post('close'));
document.addEventListener('keydown', (e) => {
    if (!S.open || S.style !== 'big' || input || rolesOn() || panelOn()) return;
    const map = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Enter: 'enter', Backspace: 'back', Escape: 'back' };
    if (map[e.key]) { e.preventDefault(); nav(map[e.key]); }
});

/* ============== MOTEUR DU MENU ============== */
function current() { return stack[stack.length - 1]; }

function build() {
    const c = current();
    if (!c) return null;
    const fn = MENUS[c.id];
    const m = fn ? fn(c.args) : { title: '?', sub: '', items: [] };
    m.items = m.items || [];
    return m;
}

const selectable = (it) => it && it.type !== 'sep' && !it.disabled;

function fixIndex(m, c, dir = 1) {
    const n = m.items.length;
    if (!n) { c.index = 0; return; }
    if (c.index >= n) c.index = n - 1;
    if (c.index < 0) c.index = 0;
    for (let k = 0; k < n && !selectable(m.items[c.index]); k++) {
        c.index = (c.index + dir + n) % n;
    }
}

function rightHtml(it, isSel) {
    switch (it.type) {
        case 'sub': return `${it.right ? `<span>${esc(it.right)}</span>` : ''}<span class="m-arrow">›</span>`;
        case 'toggle': return `<span class="m-check ${it.checked ? 'on' : ''}"></span>`;
        case 'list': {
            const opts = it.options || [];
            const label = opts.length ? optLabel(opts[listIndex(it.key, opts, it.def || 0)]) : '—';
            return `<span class="m-arrow lr">‹</span><span>${esc(label)}</span><span class="m-arrow lr">›</span>`;
        }
        case 'input': {
            const v = vals[it.key];
            return `<span>${v ? esc(v) : (isSel ? esc(T('ui_type_in')) : '—')}</span>`;
        }
        default:
            if (confirmKey && isSel && it.confirm) return `<span style="color:var(--danger)">${esc(T('ui_confirm_q'))}</span>`;
            return it.right ? `<span>${esc(rtlArrow(it.right))}</span>` : '';
    }
}

// Droite à gauche : la flèche « › » d'un bouton (mode Grand) pointe vers la gauche.
const rtlArrow = (s) => (document.documentElement.dir === 'rtl' ? String(s).replace(/›/g, '‹') : s);

function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

/* Tableau de bord (mode Petit) : actualisation automatique seulement tant que l'écran est affiché. */
let dashTimer = null;
function syncDashTimer() {
    const c = current();
    const want = S.open && c && c.id === 'dash' && !panelOn();
    if (want && !dashTimer) dashTimer = setInterval(() => post('dashRequest'), Math.max(2, Number(S.cfg.dashRefresh) || 10) * 1000);
    else if (!want && dashTimer) { clearInterval(dashTimer); dashTimer = null; }
}

function render() {
    syncDashTimer();
    if (!S.open) return;
    const c = current();
    const m = build();
    if (!m) return;
    fixIndex(m, c);
    $('#m-title').textContent = m.title;
    $('#m-sub').textContent = m.sub || '';
    $('#m-online').textContent = T('ui_n_online', S.players.length);

    const n = m.items.length;
    const selCount = m.items.filter(selectable).length;
    const pos = m.items.slice(0, c.index + 1).filter(selectable).length;
    $('#m-count').textContent = selCount ? `${pos}/${selCount}` : '0/0';
    $('#m-progress').style.width = selCount ? `${(pos / selCount) * 100}%` : '0';

    let start = 0;
    if (n > MAX_ROWS) start = Math.min(Math.max(0, c.index - Math.floor(MAX_ROWS / 2)), n - MAX_ROWS);
    const rows = [];
    for (let i = start; i < Math.min(n, start + MAX_ROWS); i++) {
        const it = m.items[i];
        const isSel = i === c.index;
        const cls = ['m-row'];
        if (it.type === 'sep') cls.push('sep');
        if (isSel) cls.push('sel');
        if (it.disabled) cls.push('disabled');
        if (it.danger) cls.push('danger');
        rows.push(`<div class="${cls.join(' ')}" data-i="${i}">${it.type === 'sep' ? '' : iconHtml(it.icon)}<span class="m-label">${esc(it.label)}${S.style === 'big' && it.desc && it.type !== 'sep' ? `<small>${esc(it.desc)}</small>` : ''}</span><span class="m-right">${it.type === 'sep' ? '' : rightHtml(it, isSel)}</span></div>`);
    }
    $('#m-list').innerHTML = rows.join('');
    if (S.style === 'big') renderSide();
    $('#m-more').classList.toggle('hidden', n <= MAX_ROWS);

    const it = m.items[c.index];
    let desc = (it && it.desc) || '';
    if (it && it.confirm && confirmKey) desc = T('ui_confirm_enter');
    $('#m-desc').textContent = desc;
}

function push(id, args) {
    stack.push({ id, args, index: 0 });
    confirmKey = null;
    render();
}

function back() {
    confirmKey = null;
    if (stack.length > 1) {
        stack.pop();
        render();
        return;
    }
    const root = stack[0];
    if (root && root.spec) {
        // Retour au viseur du mode spec
        stack = [];
        hideMenu(false);
        post('specResume');
        return;
    }
    post('close');
}

function nav(key) {
    if (!S.open || input) return;
    const c = current();
    const m = build();
    if (!c || !m) return;
    fixIndex(m, c);
    const it = m.items[c.index];
    const n = m.items.length;

    if (key === 'up' || key === 'down') {
        const dir = key === 'up' ? -1 : 1;
        if (n) {
            c.index = (c.index + dir + n) % n;
            fixIndex(m, c, dir);
        }
        confirmKey = null;
        render();
    } else if ((key === 'left' || key === 'right') && it && it.type === 'list') {
        const opts = it.options || [];
        if (opts.length) {
            const i = listIndex(it.key, opts, it.def || 0);
            sel[it.key] = (i + (key === 'left' ? -1 : 1) + opts.length) % opts.length;
            if (it.onChange) it.onChange(sel[it.key]);
        }
        render();
    } else if (key === 'enter' && selectable(it)) {
        activate(it, c);
    } else if (key === 'back') {
        back();
    }
}

function activate(it, c) {
    if (it.confirm) {
        const k = `${c.id}:${c.index}`;
        if (confirmKey !== k) { confirmKey = k; render(); return; }
        confirmKey = null;
    }
    switch (it.type) {
        case 'sub':
            if (it.onEnter) it.onEnter();
            push(it.to, it.args);
            break;
        case 'input':
            openInput(it);
            break;
        default:
            if (it.action) it.action();
            render();
    }
}

/* ============== SAISIE TEXTE ============== */
function openInput(it) {
    input = it;
    const box = $('#m-input');
    const f = $('#m-input-field');
    $('#m-input-label').textContent = it.label;
    f.type = 'text';
    f.inputMode = it.numeric ? 'numeric' : 'text';
    f.placeholder = it.placeholder || '';
    if (it.max) f.maxLength = it.max; else f.removeAttribute('maxlength');
    f.value = vals[it.key] || '';
    box.classList.remove('hidden');
    post('inputFocus', { focus: true });
    setTimeout(() => { f.focus(); f.select(); }, 30);
}

function closeInput(submit) {
    if (!input) return;
    const it = input;
    const f = $('#m-input-field');
    let v = f.value.trim();
    if (submit) {
        if (it.numeric && v !== '' && isNaN(parseInt(v, 10))) v = '';
        vals[it.key] = v;
        if (it.onSubmit) it.onSubmit(v);
    }
    input = null;
    f.blur();
    $('#m-input').classList.add('hidden');
    post('inputFocus', { focus: false });
    render();
}

$('#m-input-field').addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { e.preventDefault(); closeInput(true); }
    else if (e.key === 'Escape') { e.preventDefault(); closeInput(false); }
});

/* ============== AFFICHAGE ============== */
function showMenu(reset) {
    S.open = true;
    if (reset || !stack.length || (stack[0] && stack[0].spec)) stack = [{ id: 'root', index: 0 }];
    $('#spec').classList.add('hidden');
    $('#menu').classList.remove('hidden');
    render();
}

function hideMenu(notify) {
    if (S.open && notify !== false) post('menuHidden');
    S.open = false;
    if (input) { input = null; $('#m-input').classList.add('hidden'); }
    $('#menu').classList.add('hidden');
    syncDashTimer();
}

function copyText(text) {
    try {
        const ta = document.createElement('textarea');
        ta.value = text; ta.style.position = 'fixed'; ta.style.opacity = '0';
        document.body.appendChild(ta); ta.focus(); ta.select();
        document.execCommand('copy');
        document.body.removeChild(ta);
    } catch (e) {}
}

/* Texte du viseur du mode spec (touches de la config). */
function specHint() {
    $('#sp-hint').innerHTML = `${esc(T('ui_spec_aim'))} · <b>[${esc(S.cfg.keys.spec || 'F')}]</b> ${esc(T('ui_options'))} · <b>[${esc(S.cfg.keys.open || 'F6')}]</b> ${esc(T('ui_quit'))}`;
}

/* Langue reçue (html/i18n.js) : les textes calculés en JS sont refaits. */
window.addEventListener('pop:i18n', () => { buildDurations(); specHint(); render(); });

/* ============== MESSAGES DEPUIS LUA ============== */
window.addEventListener('message', (ev) => {
    const m = ev.data || {};
    switch (m.action) {
        case 'config':
            S.cfg = {
                keys: m.keys || {}, weathers: m.weathers || [],
                pedModels: m.pedModels || [], quickVehicles: m.quickVehicles || [],
                dashRefresh: Number(m.dashRefresh) || 10,
                banDurations: Array.isArray(m.banDurations) && m.banDurations.length ? m.banDurations : [0, 60, 1440, 10080, 43200],
                reportMaxLength: Number(m.reportMaxLength) || 250,
            };
            buildDurations();
            specHint();
            break;
        case 'open':
            S.style = m.style === 'big' ? 'big' : 'list';
            MAX_ROWS = S.style === 'big' ? 9 : 10;
            $('#menu').classList.toggle('big', S.style === 'big');
            showMenu(m.reset === true);
            break;
        case 'perms': S.perms = m.perms || {}; render(); break;
        case 'roles': S.roles = m.data || null; S.rdraft = {}; render(); if (window.RolesUI) window.RolesUI.data(S.roles); break;
        case 'roleMembers': S.rmembers[m.id] = m.list || []; render(); if (window.RolesUI) window.RolesUI.members(m.id, m.list || []); break;
        case 'close': hideMenu(false); $('#spec').classList.add('hidden'); if (window.RolesUI) window.RolesUI.hide(); if (window.PanelUI) window.PanelUI.hide(); break;
        /* ---- v2 ---- */
        case 'dash':
            S.dash = m.data || null;
            if (S.dash && typeof S.dash.duty === 'boolean') S.duty = S.dash.duty;
            render();
            break;
        case 'duty':
            S.duty = m.state === true;
            if (S.dash) S.dash.duty = S.duty;
            render();
            break;
        case 'reports':
            if (m.scope === 'history') S.reportsHistory = m.list || [];
            else S.reports = m.list || [];
            if (typeof m.openCount === 'number') S.reportOpenCount = m.openCount;
            render();
            break;
        case 'report': S.report = m.data || null; render(); break;
        case 'reportUpdate': {
            const r = m.data;
            if (typeof m.openCount === 'number') S.reportOpenCount = m.openCount;
            if (r && r.id != null) {
                const i = S.reports.findIndex(x => x.id === r.id);
                if (r.status === 'closed') { if (i >= 0) S.reports.splice(i, 1); }
                else if (i >= 0) S.reports[i] = r;
                else S.reports.push(r);
                const c = current();
                if (S.open && !panelOn() && c && c.id === 'report' && c.args && c.args.id === r.id) post('reportGet', { id: r.id });
            }
            render();
            break;
        }
        case 'sanctionsFound': S.sanctionsFound = m.list || []; S.sanctionsQuery = m.query || ''; render(); break;
        case 'sanctionsHistory': S.sanctionsHist = m.data || null; render(); break;
        case 'teleports': S.teleports = m.list || []; S.tpCanManage = m.canManage === true; render(); break;
        case 'discord': S.discord = m.list || []; render(); break;
        case 'nav': nav(m.key); break;
        case 'players': S.players = m.list || []; render(); break;
        case 'items': S.items = m.list || []; render(); break;
        case 'jobs': S.jobs = m.list || []; render(); break;
        case 'vehicles': S.vehicles = m.list || []; render(); break;
        case 'staffChars': S.chars = m.list || []; render(); break;
        case 'logs': S.logs = m.list || []; render(); break;
        case 'timeWeather':
            S.tw = { hour: m.hour, minute: m.minute, frozen: m.frozen, weather: m.weather, blackout: m.blackout };
            render();
            break;
        case 'selfState': S.self = m; render(); break;
        case 'specMode':
            if (m.active) {
                hideMenu(false);
                $('#spec').classList.remove('hidden');
                $('#sp-target').classList.add('hidden');
            } else {
                $('#spec').classList.add('hidden');
            }
            break;
        case 'specTarget':
            if (!m.sid) { $('#sp-target').classList.add('hidden'); break; }
            $('#sp-target').classList.remove('hidden');
            $('#sp-name').textContent = `[${m.sid}] ${m.name}`;
            $('#sp-dist').textContent = `${m.dist} m`;
            break;
        case 'specOpen':
            $('#spec').classList.add('hidden');
            stack = [{ id: 'player', args: { id: m.sid, name: m.name }, index: 0, spec: true }];
            S.open = true;
            $('#menu').classList.remove('hidden');
            render();
            break;
        case 'copyText': copyText(m.text); break;
    }
    if (m.action !== 'close' && window.PanelUI) window.PanelUI.data(m.action, m);
});

/* ============== GESTION DES RÔLES (html/roles.js) ============== */
function rolesOn() { return !!(window.RolesUI && window.RolesUI.isOpen()); }
function openRoles() { if (window.RolesUI) window.RolesUI.show(); }
window.AdminPost = post;
window.AdminPlayers = () => S.players;

/* ============== PANNEAUX GRAND (html/panels.js + p-*.js) ============== */
function panelOn() { return !!(window.PanelUI && window.PanelUI.isOpen()); }
function openPanel(page, args) { if (window.PanelUI) window.PanelUI.open(page, args); }
window.AdminCopy = copyText;
window.AdminRender = () => render();
window.AdminFmt = { date: fmtDate, time: fmtTime, dur: durLabel, sanction: sanctionLabel, status: sanctionStatus, counts: countsText, typeLabel: TYPE_LABEL, pad };
window.AdminPersonas = { count: () => loadPersonas().length, importAll: importPersonas };
