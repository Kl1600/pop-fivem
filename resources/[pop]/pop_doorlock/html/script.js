const body       = document.body;
const hubView    = document.getElementById('hub-view');
const formView   = document.getElementById('form-view');
const detailView = document.getElementById('detail-view');

const groupList  = document.getElementById('groupList');
const groupTotal = document.getElementById('groupTotal');

const doorCount     = document.getElementById('doorCount');
const labelInput    = document.getElementById('label');
const distanceInput = document.getElementById('distance');
const lockedInput   = document.getElementById('locked');
const errorBox      = document.getElementById('error');

const detailTitle      = document.getElementById('detailTitle');
const detailLabel      = document.getElementById('detailLabel');
const detailDistance   = document.getElementById('detailDistance');
const detailLocked     = document.getElementById('detailLocked');
const keyStatus        = document.getElementById('keyStatus');
const keyActions       = document.getElementById('key-actions');
const doorList         = document.getElementById('doorList');
const detailDoorTotal  = document.getElementById('detailDoorTotal');

const RESOURCE = 'pop_doorlock';
let currentGid = null;

/* ---------- LANGUE (table envoyée par Lua : GetLocaleTable) ---------- */
let locale = {};
function t(key, ...args) {
    let text = typeof locale[key] === 'string' ? locale[key] : key;
    args.forEach((a) => { text = text.replace(/%[sd]/, String(a)); });
    return text;
}
function applyLocale(table) {
    if (table) locale = table;
    document.documentElement.dir = locale._rtl ? 'rtl' : 'ltr';
    document.querySelectorAll('[data-i18n]').forEach((el) => { el.textContent = t(el.dataset.i18n); });
    document.querySelectorAll('[data-i18n-title]').forEach((el) => { el.title = t(el.dataset.i18nTitle); });
    document.querySelectorAll('[data-i18n-placeholder]').forEach((el) => { el.placeholder = t(el.dataset.i18nPlaceholder); });
}
function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined) n.textContent = text;
    return n;
}

function post(name, data) {
    return fetch(`https://${RESOURCE}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {}),
    }).catch(() => {});
}

function showWindow() { body.classList.remove('hidden'); }
function hideAll() {
    body.classList.add('hidden');
    hubView.classList.add('hidden');
    formView.classList.add('hidden');
    detailView.classList.add('hidden');
}

/* ---------- HUB ---------- */
function renderHub(groups) {
    groups = groups || [];
    groupTotal.textContent = groups.length;
    groupList.innerHTML = '';

    if (groups.length === 0) {
        groupList.appendChild(el('div', 'empty', t('ui_no_group')));
    } else {
        groups.forEach((g) => {
            const li = document.createElement('li');
            li.style.cursor = 'pointer';
            li.title = t('ui_click_configure');
            li.onclick = () => post('openDetail', { gid: g.gid });

            const id = document.createElement('span');
            id.className = 'li-id';
            id.textContent = '#' + g.gid;
            li.appendChild(id);

            const meta = document.createElement('div');
            meta.className = 'li-meta';
            const access = g.hasKey ? t('ui_access_key') : (g.source === 'config' ? t('ui_access_job') : t('ui_access_none'));
            const origin = g.source === 'config' ? 'config.lua' : 'doorbuilder';
            meta.appendChild(el('div', 'li-name', g.label || ('#' + g.gid)));
            meta.appendChild(el('div', 'li-sub', `${t('ui_doors_count', g.count)} · ${access} · ${origin}`));
            li.appendChild(meta);

            const actions = document.createElement('div');
            actions.className = 'li-actions';

            if (g.hasKey) {
                const giveBtn = document.createElement('button');
                giveBtn.className = 'mini key';
                giveBtn.textContent = '🔑';
                giveBtn.title = t('ui_receive_key_title');
                giveBtn.onclick = (e) => { e.stopPropagation(); post('giveKey', { gid: g.gid }); };
                actions.appendChild(giveBtn);
            }

            const del = document.createElement('button');
            del.className = 'mini danger';
            del.textContent = '🗑';
            del.title = g.source === 'config' ? t('ui_disable_title') : t('ui_delete_title');
            del.onclick = (e) => {
                e.stopPropagation();
                const question = g.source === 'config' ? 'ui_confirm_disable' : 'ui_confirm_delete';
                if (confirm(t(question, g.label, g.count))) {
                    post('deleteGroup', { gid: g.gid });
                }
            };
            actions.appendChild(del);

            li.appendChild(actions);
            groupList.appendChild(li);
        });
    }

    showWindow();
    formView.classList.add('hidden');
    detailView.classList.add('hidden');
    hubView.classList.remove('hidden');
}

/* ---------- FORMULAIRE (création) ---------- */
function showForm(count) {
    doorCount.textContent = count || 0;
    errorBox.classList.add('hidden');
    labelInput.value = '';
    distanceInput.value = '2.5';
    lockedInput.checked = true;

    showWindow();
    hubView.classList.add('hidden');
    detailView.classList.add('hidden');
    formView.classList.remove('hidden');
    setTimeout(() => labelInput.focus(), 30);
}

function saveForm() {
    const label = labelInput.value.trim();
    if (!label) {
        errorBox.classList.remove('hidden');
        labelInput.focus();
        return;
    }
    post('saveForm', {
        label: label,
        distance: parseFloat(distanceInput.value) || 2.5,
        locked: lockedInput.checked,
    });
    hideAll();
}

/* ---------- DETAIL / CONFIG D'UN GROUPE ---------- */
function renderDetail(detail) {
    if (!detail) { return; }
    currentGid = detail.gid;

    detailTitle.textContent = `#${detail.gid} · ${detail.label}`;
    detailLabel.value = detail.label;
    detailDistance.value = detail.distance;
    detailLocked.checked = !!detail.locked;

    keyActions.innerHTML = '';
    if (detail.hasKey) {
        keyStatus.textContent = t('ui_key_active');
        keyStatus.className = 'li-tag adm';

        const give = document.createElement('button');
        give.className = 'key';
        give.textContent = t('ui_receive_key');
        give.onclick = () => post('giveKey', { gid: currentGid });
        keyActions.appendChild(give);

        const regen = document.createElement('button');
        regen.className = 'danger';
        regen.textContent = t('ui_regen_key');
        regen.title = t('ui_regen_title');
        regen.onclick = () => {
            if (confirm(t('ui_confirm_regen'))) {
                post('regenKey', { gid: currentGid });
            }
        };
        keyActions.appendChild(regen);
    } else {
        keyStatus.textContent = detail.source === 'config' ? t('ui_key_job') : t('ui_key_none');
        keyStatus.className = 'li-tag';

        const assign = document.createElement('button');
        assign.className = 'primary';
        assign.textContent = t('ui_assign_key');
        assign.title = t('ui_assign_title');
        assign.onclick = () => post('assignKey', { gid: currentGid });
        keyActions.appendChild(assign);
    }

    detailDoorTotal.textContent = detail.doors.length;
    doorList.innerHTML = '';
    detail.doors.forEach((d) => {
        const li = document.createElement('li');

        const id = document.createElement('span');
        id.className = 'li-id';
        id.textContent = '#' + d.doorId;
        li.appendChild(id);

        const meta = document.createElement('div');
        meta.className = 'li-meta';
        meta.appendChild(el('div', 'li-name', String(d.model)));
        meta.appendChild(el('div', 'li-sub', d.state ? t('ui_locked') : t('ui_unlocked')));
        li.appendChild(meta);

        const actions = document.createElement('div');
        actions.className = 'li-actions';
        const del = document.createElement('button');
        del.className = 'mini danger';
        del.textContent = '🗑';
        del.title = t('ui_remove_door_title');
        del.onclick = () => {
            if (confirm(t('ui_confirm_remove_door'))) {
                post('removeDoor', { gid: currentGid, doorId: d.doorId });
            }
        };
        actions.appendChild(del);
        li.appendChild(actions);

        doorList.appendChild(li);
    });

    showWindow();
    hubView.classList.add('hidden');
    formView.classList.add('hidden');
    detailView.classList.remove('hidden');
}

function saveDetail() {
    if (!currentGid) return;
    post('updateGroup', {
        gid: currentGid,
        label: detailLabel.value.trim(),
        distance: parseFloat(detailDistance.value) || 2.5,
        locked: detailLocked.checked,
    });
}

/* ---------- MESSAGES NUI ---------- */
window.addEventListener('message', (e) => {
    const msg = e.data || {};
    if (msg.locale) applyLocale(msg.locale);
    if (msg.action === 'locale') applyLocale(msg.data);
    else if (msg.action === 'hub') renderHub(msg.groups);
    else if (msg.action === 'form') showForm(msg.count);
    else if (msg.action === 'detail') renderDetail(msg.detail);
});

/* ---------- BOUTONS ---------- */
document.getElementById('create').onclick     = () => { post('startSelection'); hideAll(); };
document.getElementById('closeHub').onclick   = () => { post('closeHub'); hideAll(); };
document.getElementById('saveForm').onclick   = saveForm;
document.getElementById('cancelForm').onclick = () => { post('cancelForm'); hideAll(); };

document.getElementById('backToHub').onclick   = () => post('backToHub');
document.getElementById('saveDetail').onclick  = saveDetail;
document.getElementById('deleteFromDetail').onclick = () => {
    if (!currentGid) return;
    if (confirm(t('ui_confirm_delete_all'))) {
        post('deleteGroup', { gid: currentGid });
    }
};

document.addEventListener('keyup', (e) => {
    if (!formView.classList.contains('hidden')) {
        if (e.key === 'Enter') saveForm();
        if (e.key === 'Escape') { post('cancelForm'); hideAll(); }
    } else if (!detailView.classList.contains('hidden')) {
        if (e.key === 'Escape') post('backToHub');
    } else if (!hubView.classList.contains('hidden')) {
        if (e.key === 'Escape') { post('closeHub'); hideAll(); }
    }
});
