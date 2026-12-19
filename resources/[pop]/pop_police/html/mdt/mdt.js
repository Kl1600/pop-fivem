/* Application Police de POP Tab. Tout texte venu du serveur passe par textContent.
   Les appels passent par la tablette (pop-app:call) ; le serveur revérifie le métier. */
(function () {
  'use strict';
  var APP = 'pop_police_mdt', seq = 0, pending = {}, penal = null, tab = 'home';
  var view = document.getElementById('view');

  function call(action, data) {
    return new Promise(function (resolve) {
      var id = ++seq;
      pending[id] = resolve;
      window.parent.postMessage({ type: 'pop-app:call', appId: APP, action: action, data: data || {}, id: id }, '*');
      setTimeout(function () { if (pending[id]) { delete pending[id]; resolve({ err: 'serveur' }); } }, 8000);
    });
  }
  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.type === 'pop-app:init') {
      document.documentElement.classList.toggle('dark', !!m.dark);
      if (m.accent) document.documentElement.style.setProperty('--acc', m.accent);
      if (m.rtl) document.documentElement.dir = 'rtl';
    } else if (m.type === 'pop-app:result' && pending[m.id]) {
      var r = pending[m.id]; delete pending[m.id];
      r(m.ok === false ? { err: (m.data && m.data.err) || m.err || 'serveur' } : (m.data || {}));
    }
  });

  // Petit constructeur d'éléments (aucun innerHTML avec des données).
  function el(tag, attrs, kids) {
    var n = document.createElement(tag);
    Object.keys(attrs || {}).forEach(function (k) {
      if (k === 'text') n.textContent = attrs[k];
      else if (k === 'on') Object.keys(attrs.on).forEach(function (ev) { n.addEventListener(ev, attrs.on[ev]); });
      else n.setAttribute(k, attrs[k]);
    });
    (kids || []).forEach(function (c) { if (c) n.appendChild(typeof c === 'string' ? document.createTextNode(c) : c); });
    return n;
  }
  function clear() { while (view.firstChild) view.removeChild(view.firstChild); }
  var ERR = { pas_droit: 'Vous n’avez pas les droits nécessaires.', introuvable: 'Introuvable.', champ_requis: 'Champ requis.', trop_vite: 'Patientez un instant.', serveur: 'Erreur du serveur. Réessayez.' };
  var tt;
  function toast(t) { var n = document.getElementById('toast'); n.textContent = t; n.classList.add('on'); clearTimeout(tt); tt = setTimeout(function () { n.classList.remove('on'); }, 2200); }
  function money(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ') + ' $'; }
  function initials(name) { return (name || '?').split(' ').map(function (p) { return p.charAt(0); }).join('').slice(0, 2).toUpperCase(); }
  function loading() { clear(); view.appendChild(el('p', { class: 'empty', text: 'Chargement…' })); }
  function row(main, sub, right, onClick) {
    return el('div', { class: 'row' + (onClick ? ' click' : ''), on: onClick ? { click: onClick } : {} }, [
      el('div', { class: 'main' }, [el('b', { text: main }), sub ? el('small', { text: sub }) : null]), right || null]);
  }
  function list(items, empty) {
    var l = el('div', { class: 'list' });
    if (!items.length) l.appendChild(el('div', { class: 'empty', text: empty }));
    items.forEach(function (i) { l.appendChild(i); });
    return l;
  }

  // ---- Accueil : chiffres, puis trois colonnes (derniers dossiers, annonces, agents en service).
  var units = [];
  function header(d) {
    if (!d.me) return;
    document.getElementById('me').textContent = d.me;
    document.getElementById('av').textContent = initials(d.me);
    document.getElementById('grade').textContent = d.grade || '';
    document.getElementById('cs').textContent = '#' + d.callsign;
  }
  function col(title, action, kids) {
    return el('div', { class: 'col' }, [el('div', { class: 'ch' }, [el('span', { text: title }), action || null])].concat(kids));
  }
  function home() {
    loading();
    call('home').then(function (d) {
      clear();
      if (d.err) return view.appendChild(el('p', { class: 'empty', text: ERR[d.err] || ERR.serveur }));
      header(d); units = d.units || [];
      view.appendChild(el('div', { class: 'tiles' }, [
        el('div', { class: 'tile' }, [el('b', { text: String(d.agents) }), el('span', { text: 'Agents en service' })]),
        el('div', { class: 'tile' }, [el('b', { text: String(d.warrants || 0) }), el('span', { text: 'Mandats actifs' })]),
        el('div', { class: 'tile' }, [el('b', { text: String(d.unpaid) }), el('span', { text: 'Amendes impayées' })]),
        el('div', { class: 'tile' }, [el('b', { text: String(d.jailed) }), el('span', { text: 'Personnes en prison' })]),
      ]));
      var recent = (d.recent || []).map(function (r) {
        return row(r.name, (r.offenses || []).join(', ') + ' · ' + r.date, r.sentence ? el('span', { class: 'pill bad', text: r.sentence + ' min' }) : null, function () { citizen(r.ref); });
      });
      if (!recent.length) recent = [el('p', { class: 'empty', text: 'Aucun dossier pour le moment.' })];

      // Annonces : formulaire replié sous le bouton « Nouvelle ».
      var form = el('div', { class: 'compose', style: 'display:none' });
      var ti = el('input', { type: 'text', placeholder: 'Titre', maxlength: '80', 'aria-label': 'Titre de l’annonce' });
      var bo = el('input', { type: 'text', placeholder: 'Message (facultatif)', maxlength: '600', 'aria-label': 'Message' });
      var send = el('button', { class: 'btn', type: 'button', text: 'Publier' });
      send.addEventListener('click', function () {
        if (!ti.value.trim()) { toast('Donnez un titre à l’annonce.'); return; }
        send.disabled = true;
        call('postBulletin', { title: ti.value, body: bo.value }).then(function (r) {
          send.disabled = false;
          if (r.err) return toast(ERR[r.err] || ERR.serveur);
          toast('Annonce publiée.'); home();
        });
      });
      form.appendChild(ti); form.appendChild(bo); form.appendChild(send);
      var posts = (d.bulletin || []).map(function (b) {
        var del = b.mine ? el('button', { class: 'del', type: 'button', text: 'Retirer', on: { click: function () {
          call('deleteBulletin', { id: b.id }).then(function (r) { if (r.err) return toast(ERR[r.err] || ERR.serveur); home(); });
        } } }) : null;
        var n = row(b.title, (b.body ? b.body + ' · ' : '') + b.date + ' · ' + (b.author || ''), del);
        n.classList.add('post');
        return n;
      });
      if (!posts.length) posts = [el('p', { class: 'empty', text: 'Aucune annonce.' })];
      var add = el('button', { class: 'btn', type: 'button', text: '+ Nouvelle', on: { click: function () { form.style.display = form.style.display === 'none' ? 'flex' : 'none'; ti.focus(); } } });

      var us = units.map(function (u) {
        return el('div', { class: 'unit' }, [el('span', { class: 'cs', text: '#' + u.id }), u.grade ? el('span', { class: 'g', text: u.grade }) : null, el('span', { text: u.name })]);
      });
      if (!us.length) us = [el('p', { class: 'empty', text: 'Personne en service.' })];

      view.appendChild(el('div', { class: 'cols' }, [
        col('Derniers dossiers', null, recent),
        col('Annonces', add, [form].concat(posts)),
        col('Agents en service', null, us),
      ]));
    });
  }

  function unitsView() {
    loading();
    call('home').then(function (d) {
      clear(); header(d);
      view.appendChild(el('h2', { text: 'Agents en service' }));
      view.appendChild(list((d.units || []).map(function (u) {
        return row(u.name, u.grade || '', el('span', { class: 'cs', text: '#' + u.id }));
      }), 'Personne en service.'));
    });
  }

  // ---- Mandats
  function warrants() {
    loading();
    call('warrants').then(function (d) {
      clear();
      view.appendChild(el('h2', { text: 'Mandats actifs' }));
      view.appendChild(list((d.list || []).map(function (w) {
        return row(w.name, w.reason + ' · ' + w.date + ' · agent ' + (w.officer || ''), el('span', { class: 'pill bad', text: 'Recherché' }), function () { citizen(w.ref); });
      }), 'Aucun mandat actif.'));
      view.appendChild(el('p', { class: 'foot', text: 'Un mandat s’émet depuis la fiche d’un citoyen.' }));
    });
  }

  // ---- Citoyens
  function citizens() {
    clear();
    view.appendChild(el('h2', { text: 'Citoyens' }));
    var input = el('input', { type: 'text', placeholder: 'Nom ou prénom', 'aria-label': 'Rechercher un citoyen' });
    var res = el('div');
    function go() {
      var q = input.value.trim();
      if (q.length < 2) { toast('Tapez au moins 2 caractères.'); return; }
      call('search', { q: q }).then(function (d) {
        while (res.firstChild) res.removeChild(res.firstChild);
        res.appendChild(list((d.list || []).map(function (c) { return row(c.name, c.dob ? 'Né(e) le ' + c.dob : '', null, function () { citizen(c.ref); }); }), 'Aucun résultat pour « ' + q + ' ».'));
      });
    }
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') go(); });
    view.appendChild(el('div', { class: 'search' }, [input, el('button', { class: 'btn', type: 'button', text: 'Rechercher', on: { click: go } })]));
    view.appendChild(res);
    input.focus();
  }

  function citizen(ref) {
    loading();
    Promise.all([call('citizen', { ref: ref }), penal ? Promise.resolve(penal) : call('penal')]).then(function (r) {
      var d = r[0]; penal = r[1];
      clear();
      if (d.err) return view.appendChild(el('p', { class: 'empty', text: ERR[d.err] || ERR.serveur }));
      view.appendChild(el('button', { class: 'back', type: 'button', text: '‹ Citoyens', on: { click: function () { setTab('citizens'); } } }));
      view.appendChild(el('div', { class: 'head' }, [el('span', { class: 'avatar', text: initials(d.name) }), el('h2', { text: d.name })]));
      view.appendChild(el('h3', { text: 'Identité' }));
      view.appendChild(el('div', { class: 'kv' }, [
        el('div', {}, [el('small', { text: 'Naissance' }), el('b', { text: d.dob || '—' })]),
        el('div', {}, [el('small', { text: 'Sexe' }), el('b', { text: d.sex === 'f' ? 'Femme' : d.sex === 'm' ? 'Homme' : '—' })]),
        el('div', {}, [el('small', { text: 'Taille' }), el('b', { text: d.height ? d.height + ' cm' : '—' })]),
        el('div', {}, [el('small', { text: 'Véhicules' }), el('b', { text: (d.vehicles || []).join(', ') || '—' })]),
      ]));
      if (d.jail) view.appendChild(el('p', { class: 'alert', text: 'En prison : ' + d.jail.minutes + ' min restantes · ' + (d.jail.reason || '') }));
      (d.warrants || []).forEach(function (w) {
        view.appendChild(el('div', { class: 'alert', style: 'display:flex;justify-content:space-between;align-items:center;gap:12px' }, [
          el('span', { text: 'Mandat actif : ' + w.reason + ' · ' + w.date }),
          el('button', { class: 'btn', type: 'button', text: 'Clore (arrêté)', on: { click: function () {
            call('closeWarrant', { id: w.id }).then(function (r) { if (r.err) return toast(ERR[r.err] || ERR.serveur); toast('Mandat clos.'); citizen(ref); });
          } } }),
        ]));
      });

      view.appendChild(el('h3', { text: 'Casier judiciaire' }));
      view.appendChild(list((d.records || []).map(function (c) {
        return row((c.offenses || []).join(', '), c.date + ' · agent ' + (c.officer || '') + (c.note ? ' · ' + c.note : ''), c.sentence ? el('span', { class: 'pill bad', text: c.sentence + ' min' }) : el('span', { class: 'pill', text: 'Sans peine' }));
      }), 'Casier vierge.'));

      // Ajout au casier
      var picked = {};
      var checks = el('div', { class: 'checks' }, (penal.list || []).map(function (f) {
        var c = el('input', { type: 'checkbox' });
        c.addEventListener('change', function () { if (c.checked) picked[f.id] = true; else delete picked[f.id]; });
        return el('label', {}, [c, f.label]);
      }));
      var sentence = el('input', { type: 'number', min: '0', max: String(penal.maxSentence || 120), value: '0', 'aria-label': 'Peine en minutes', style: 'width:140px' });
      var note = el('input', { type: 'text', placeholder: 'Note (facultatif)', maxlength: '500', 'aria-label': 'Note' });
      var add = el('button', { class: 'btn', type: 'button', text: 'Ajouter au casier' });
      add.addEventListener('click', function () {
        var ids = Object.keys(picked);
        if (!ids.length) { toast('Choisissez au moins une infraction.'); return; }
        add.disabled = true;
        call('addRecord', { ref: ref, ids: ids, sentence: Number(sentence.value) || 0, note: note.value }).then(function (res) {
          add.disabled = false;
          if (res.err) return toast(ERR[res.err] || ERR.serveur);
          toast('Ajouté au casier.'); citizen(ref);
        });
      });
      view.appendChild(el('h3', { text: 'Ajouter au casier' }));
      view.appendChild(el('div', { class: 'form' }, [checks, el('div', { class: 'formrow' }, [el('span', { text: 'Peine (min)' }), sentence, note, add])]));
      view.appendChild(el('p', { class: 'foot', text: 'Peine maximale : ' + (penal.maxSentence || 120) + ' minutes. L’ajout est signé à votre nom.' }));

      view.appendChild(el('h3', { text: 'Amendes' }));
      view.appendChild(list((d.fines || []).map(function (f) {
        return row(money(f.amount), (f.offenses || []).join(', ') + ' · ' + f.date, el('span', { class: 'pill ' + (f.paid ? 'ok' : 'bad'), text: f.paid ? 'Payée' : 'Impayée' }));
      }), 'Aucune amende.'));

      view.appendChild(el('h3', { text: 'Émettre un mandat' }));
      var wr = el('input', { type: 'text', placeholder: 'Motif du mandat', maxlength: '300', 'aria-label': 'Motif du mandat' });
      var wb = el('button', { class: 'btn', type: 'button', text: 'Émettre' });
      wb.addEventListener('click', function () {
        if (!wr.value.trim()) { toast('Indiquez le motif.'); return; }
        wb.disabled = true;
        call('addWarrant', { ref: ref, reason: wr.value }).then(function (r) {
          wb.disabled = false;
          if (r.err) return toast(ERR[r.err] || ERR.serveur);
          toast('Mandat émis.'); citizen(ref);
        });
      });
      view.appendChild(el('div', { class: 'formrow' }, [wr, wb]));

      view.appendChild(el('h3', { text: 'Notes' }));
      view.appendChild(list((d.notes || []).map(function (n) { return row(n.text, n.date + ' · agent ' + (n.officer || '')); }), 'Aucune note.'));
      var ntext = el('input', { type: 'text', placeholder: 'Ajouter une note au dossier', maxlength: '500', 'aria-label': 'Nouvelle note' });
      var nbtn = el('button', { class: 'btn', type: 'button', text: 'Ajouter' });
      nbtn.addEventListener('click', function () {
        if (!ntext.value.trim()) return;
        nbtn.disabled = true;
        call('addNote', { ref: ref, text: ntext.value }).then(function (res) {
          nbtn.disabled = false;
          if (res.err) return toast(ERR[res.err] || ERR.serveur);
          toast('Note ajoutée.'); citizen(ref);
        });
      });
      view.appendChild(el('div', { class: 'search', style: 'margin-top:10px' }, [ntext, nbtn]));
    });
  }

  // ---- Véhicules
  function vehicles() {
    clear();
    view.appendChild(el('h2', { text: 'Véhicules' }));
    var input = el('input', { type: 'text', placeholder: 'Plaque', 'aria-label': 'Rechercher une plaque' });
    var res = el('div');
    function go() {
      var q = input.value.trim();
      if (q.length < 2) { toast('Tapez au moins 2 caractères.'); return; }
      call('vehicle', { plate: q }).then(function (d) {
        while (res.firstChild) res.removeChild(res.firstChild);
        res.appendChild(list((d.list || []).map(function (v) {
          return row(v.plate, v.owner ? 'Propriétaire : ' + v.owner : 'Propriétaire inconnu', null, v.ref ? function () { citizen(v.ref); } : null);
        }), 'Aucune plaque trouvée.'));
      });
    }
    input.addEventListener('keydown', function (e) { if (e.key === 'Enter') go(); });
    view.appendChild(el('div', { class: 'search' }, [input, el('button', { class: 'btn', type: 'button', text: 'Rechercher', on: { click: go } })]));
    view.appendChild(res);
    input.focus();
  }

  // ---- Amendes
  function fines(unpaid) {
    loading();
    call('fines', { unpaid: !!unpaid }).then(function (d) {
      clear();
      view.appendChild(el('h2', { text: 'Amendes' }));
      view.appendChild(el('div', { class: 'center' }, [el('div', { class: 'seg', role: 'tablist' }, [
        el('button', { class: unpaid ? '' : 'on', type: 'button', role: 'tab', text: 'Toutes', on: { click: function () { fines(false); } } }),
        el('button', { class: unpaid ? 'on' : '', type: 'button', role: 'tab', text: 'Impayées', on: { click: function () { fines(true); } } }),
      ])]));
      view.appendChild(list((d.list || []).map(function (f) {
        return row(f.name + ' · ' + money(f.amount), (f.offenses || []).join(', ') + ' · ' + f.date + ' · agent ' + (f.officer || ''),
          el('span', { class: 'pill ' + (f.paid ? 'ok' : 'bad'), text: f.paid ? 'Payée' : 'Impayée' }), function () { citizen(f.ref); });
      }), 'Aucune amende.'));
    });
  }

  // ---- Code pénal
  function penalView() {
    loading();
    (penal ? Promise.resolve(penal) : call('penal')).then(function (d) {
      penal = d;
      clear();
      view.appendChild(el('h2', { text: 'Code pénal' }));
      var cards = (d.list || []).map(function (f) {
        var sev = f.amount < 500 ? 1 : f.amount < 2000 ? 2 : 3;
        return el('div', { class: 'card sev' + sev }, [
          el('div', { class: 'l' }, [el('b', { text: f.label }), el('span', { text: ['', 'Contravention', 'Délit', 'Crime'][sev] })]),
          el('div', { class: 'a', text: money(f.amount) }),
        ]);
      });
      view.appendChild(cards.length ? el('div', { class: 'cards' }, cards) : el('p', { class: 'empty', text: 'Aucune infraction.' }));
      view.appendChild(el('p', { class: 'foot', text: 'Peine de prison maximale : ' + (d.maxSentence || 120) + ' minutes.' }));
    });
  }

  var TABS = { home: home, citizens: citizens, vehicles: vehicles, warrants: warrants, units: unitsView, fines: function () { fines(false); }, penal: penalView };
  function setTab(t) {
    tab = t;
    document.querySelectorAll('nav button').forEach(function (b) { b.classList.toggle('on', b.dataset.tab === t); });
    TABS[t]();
  }
  document.querySelectorAll('nav button').forEach(function (b) { b.addEventListener('click', function () { setTab(b.dataset.tab); }); });
  setTab('home');
})();
