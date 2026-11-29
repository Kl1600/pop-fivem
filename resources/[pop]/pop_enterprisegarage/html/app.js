const app = document.getElementById('app');

// Language table sent by Lua with each 'open' (GetLocaleTable)
let locale = {};
function t(key) {
    return typeof locale[key] === 'string' ? locale[key] : key;
}
function applyLocale(table) {
    if (!table) return;
    locale = table;
    document.documentElement.dir = locale._rtl ? 'rtl' : 'ltr';
    document.querySelectorAll('[data-i18n]').forEach(el => {
        el.textContent = t(el.getAttribute('data-i18n'));
    });
}

function post(name, data) {
    fetch(`https://${GetParentResourceName()}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {}),
    });
}

function render(vehicles) {
    const list = document.getElementById('list');
    list.textContent = '';
    if (!vehicles || vehicles.length === 0) {
        const empty = document.createElement('div');
        empty.className = 'empty';
        empty.textContent = t('ui_empty');
        list.appendChild(empty);
        return;
    }
    vehicles.forEach(v => {
        const card = document.createElement('div');
        card.className = 'veh-card';

        const info = document.createElement('div');
        info.className = 'veh-info';
        const name = document.createElement('div');
        name.className = 'veh-name';
        name.textContent = v.label || v.model;
        const plate = document.createElement('div');
        plate.className = 'veh-plate';
        plate.textContent = v.plate;
        info.appendChild(name);
        info.appendChild(plate);

        const action = document.createElement('div');
        if (v.state === 'in') {
            action.className = 'veh-action take';
            action.textContent = t('ui_take_out');
            action.onclick = () => post('takeOut', { plate: v.plate });
        } else {
            action.className = 'veh-action out';
            action.textContent = t('ui_out');
        }

        card.appendChild(info);
        card.appendChild(action);
        list.appendChild(card);
    });
}

function storeVehicle() { post('store', {}); }
function closeMenu() { post('close', {}); }

window.addEventListener('message', (e) => {
    const d = e.data;
    if (d.action === 'locale') {
        applyLocale(d.data);
    } else if (d.action === 'open') {
        applyLocale(d.locale);
        document.getElementById('garage-name').textContent = d.garage || '';
        render(d.vehicles);
        app.style.display = 'block';
    } else if (d.action === 'close') {
        app.style.display = 'none';
    }
});

document.addEventListener('keyup', (e) => {
    if (e.key === 'Escape') closeMenu();
});
