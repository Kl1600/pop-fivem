"""AllSide look + French texts for the Olentrix Christmas map, applied at install time.

Called by prepare_legion.py on the prepared resources (never stored in this repository):
  * olx_ui.lua (ours) is added to each resource that shows prompts or menus, and their native
    drawing functions (help, drawText3d, drawMenu, drawPanel, drawCard, note) are redirected
    to it: the original function is kept under another name, unused;
  * Config.Text is overridden with French texts (appended to their config.lua);
  * the few English sentences written directly in their scripts are replaced.
A patch whose target text is missing (new map version) is reported and skipped.
"""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))

# resource -> [(function header, our replacement)]
REDIRECT = {
    'olentrix_mpc_santa': [
        ('local function drawText3d(text, point)', 'local function drawText3d(text, point) OlxUI.Prompt3D(text, point) end'),
        ('local function drawMenu()', 'local function drawMenu() OlxUI.Menu(menu.title, menu.items, menu.index, Config.Text.menuHint) end'),
        ('local function drawPanel(rows)', 'local function drawPanel(rows) OlxUI.Panel(Config.Text.panelTitle, rows, Config.Text.done) end'),
        ('local function drawCard()', 'local function drawCard() OlxUI.Card(Config.Text.cardTitle, Config.Text.cardBody) end'),
    ],
    'olentrix_mpc_elf': [
        ('local function drawText3d(text, point)', 'local function drawText3d(text, point) OlxUI.Prompt3D(text, point) end'),
    ],
    'olentrix_mpc_iceshow': [
        ('local function help(msg)', 'local function help(msg) OlxUI.Help(msg) end'),
    ],
    'olentrix_mpc_coaster': [
        ('local function help(msg)', 'local function help(msg) OlxUI.Help(msg) end'),
        ('local function note(msg)', 'local function note(msg) OlxUI.Notify(msg) end'),
    ],
    'olentrix_mpc_express': [
        ('local function help(text)', 'local function help(text) OlxUI.Help(text) end'),
    ],
    'olentrix_mpc_seats': [
        ('local function help(text)', 'local function help(text) OlxUI.Help(text) end'),
        ('local function note(text)', 'local function note(text) OlxUI.Notify(text) end'),
    ],
}

# French texts (Config.Text keys), appended to config.lua.
TEXT = {
    'olentrix_mpc_santa': {
        'santaName': '~r~Père Noël~s~',
        'elfName': '~g~Lutin~s~',
        'prompt': 'Photos avec le Père Noël',
        'menuTitle': 'Photos avec le Père Noël',
        'menuHint': 'Flèches : choisir    E : valider    Retour : fermer',
        'spots': {
            'lap': {'label': 'Sur les genoux du Père Noël', 'desc': 'La photo classique.'},
            'left': {'label': 'À côté du Père Noël (gauche)', 'desc': 'Prends la pose à côté de lui.'},
            'right': {'label': 'À côté du Père Noël (droite)', 'desc': 'Prends la pose à côté de lui.'},
        },
        'taken': ' (occupé)',
        'takenDesc': "Quelqu'un y est déjà. Choisis-le pour faire la queue.",
        'notNow': 'Plus tard',
        'posesTitle': 'Prends la pose',
        'noPose': 'Juste sourire',
        'panelTitle': 'La grotte du Père Noël',
        'stepPose': 'Choisis une pose',
        'stepPhoto': 'Souris pour la photo',
        'stepLeave': 'Descendre',
        'again': 'Une autre ?',
        'newPose': 'Nouvelle pose',
        'allDone': "C'est fini",
        'wish': 'Murmure ton vœu au Père Noël',
        'done': 'Fait',
        'welcome': "Ho ho ho ! As-tu été sage cette année ?",
        'elfSqueeze': 'Tout le monde se serre... dites Joyeux Noël !',
        'gotIt': "C'est dans la boîte ! Fais ta capture d'écran maintenant (F12 sur Steam).",
        'photoWait': "Un instant, l'appareil se recharge !",
        'wishThanks': 'Je vais voir ce que les lutins peuvent faire !',
        'wishWait': 'Ho ho, un vœu à la fois ! Redemande-moi dans une minute.',
        'goodbye': 'Joyeux Noël ! File maintenant.',
        'nextVisitor': 'Place au visiteur suivant. Joyeux Noël !',
        'fairUse': 'Le Père Noël doit recevoir le visiteur suivant dans %d s...',
        'cardTitle': 'Merci de ta visite à la grotte du Père Noël !',
        'cardBody': 'Poste une lettre dans la boîte aux lettres du Père Noël près du marché, ou prends le Christmas Express.',
        'queueNext': "Le Père Noël a un visiteur. Tu es le prochain.",
        'queuePlace': "Le Père Noël a un visiteur. Tu es n°%d dans la file.",
        'lineNext': 'Tu es le prochain',
        'linePlace': 'Tu es n°%d dans la file',
        'leaveLine': 'Quitter la file',
        'yourTurn': 'À toi !',
        'turnSeconds': ' %d s',
        'missedTurn': 'Tu as raté ton tour. Reviens dans la file quand tu veux !',
        'denied': "Approche-toi d'abord de la grotte.",
        'letterTitle': 'Cher Père Noël...',
        'letterPrompt': '[E] Écrire une lettre au Père Noël',
        'letterPosted': 'Ta lettre est en route pour le pôle Nord.',
        'letterWait': 'Le Père Noël lit encore ta dernière lettre. Réessaie dans une minute.',
        'lettersPrinted': 'Lettres au Père Noël affichées dans ta console F8.',
    },
    'olentrix_mpc_elf': {
        'elfName': '~g~Lutin~s~',
        'talk': 'Parler au lutin',
        'question': 'As-tu été sage ou pas sage ?',
        'nice': 'Sage',
        'naughty': 'Pas sage',
        'niceLine': "Sage ! Voilà un sucre d'orge. Ne le dis pas aux rennes.",
        'naughtyLine': "Pas sage ? Oh là là. Quelqu'un veut te dire deux mots...",
        'thanks': 'Régale-toi ! Et reste sur la liste des enfants sages !',
        'treatNotify': "Le lutin t'a donné un sucre d'orge.",
        'cooldown': "Je t'ai déjà vu ! %s.",
        'waitSeconds': 'Reviens dans %d s',
        'waitMinutes': 'Reviens dans %d min',
        'busy': "Un à la fois, s'il te plaît !",
        'busyPrompt': 'Le lutin est occupé',
        'far': 'Approche-toi un peu !',
        'expired': 'Trop lent ! Redemande-moi.',
    },
    'olentrix_mpc_iceshow': {
        'label': 'Spectacle sur glace',
        'prompt': '~INPUT_CONTEXT~ Lancer le spectacle sur glace',
        'running': 'Le spectacle sur glace est en cours',
        'soon': 'Le spectacle sur glace commence dans %d s',
        'cooldown': 'Prochain spectacle possible dans %d min',
        'busy': 'Un spectacle est déjà en cours',
    },
    'olentrix_mpc_cutscene': {
        'inVehicle': "Descends d'abord de ton véhicule.",
        'busy': "L'intro est déjà en cours.",
    },
}

POSES = {
    'Poses': ['Saluer', 'Pouce levé', 'Bras croisés'],
    'LapPoses': ['Saluer', 'Pouce levé', "Montrer l'appareil", 'Bras en l\'air, youpi !', 'Chuchoter au Père Noël'],
}

# Sentences written directly in their scripts: (file, English source, French source).
REPLACE = [
    ('olentrix_mpc_coaster/client.lua', 'help("Press ~INPUT_CONTEXT~ to ride Santa\'s Sleigh Run")',
     'help("~INPUT_CONTEXT~ Monter dans le traîneau du Père Noël")'),
    ('olentrix_mpc_coaster/client.lua', '("The sleigh is on its way back - about %d s")',
     '("Le traîneau revient - environ %d s")'),
    ('olentrix_mpc_express/client.lua', "help('Press ~INPUT_CONTEXT~ to step off the Christmas Express')",
     "help('~INPUT_CONTEXT~ Descendre du Christmas Express')"),
    ('olentrix_mpc_express/client.lua', "help('Press ~INPUT_CONTEXT~ to board the Mirror Park Christmas Express')",
     "help('~INPUT_CONTEXT~ Monter dans le Christmas Express')"),
    ('olentrix_mpc_seats/client.lua', "help('[Backspace] Get off')", "help('[Backspace] Descendre')"),
    ('olentrix_mpc_seats/client.lua', "('Next gondola in %d s   [Backspace] Cancel')",
     "('Prochaine nacelle dans %d s   [Backspace] Annuler')"),
    ('olentrix_mpc_seats/client.lua', "help('Boarding the Ferris wheel...')", "help('Montée dans la grande roue...')"),
    ('olentrix_mpc_seats/client.lua', "help('[E] Ride the Ferris wheel')", "help('[E] Faire un tour de grande roue')"),
    ('olentrix_mpc_seats/client.lua', "help(label .. ' Stand up')", "help(label .. ' Se lever')"),
    ('olentrix_mpc_seats/client.lua', "help(label .. ' Sit')", "help(label .. ' S\\'asseoir')"),
    ('olentrix_mpc_seats/client.lua', "note('Someone is already sitting there.')",
     "note('Quelqu\\'un est déjà assis ici.')"),
    ('olentrix_mpc_ambience/server.lua', "'Light ceremony started.'", "'Cérémonie des lumières lancée.'"),
    ('olentrix_mpc_ambience/server.lua', "'A light ceremony is already running.'",
     "'Une cérémonie des lumières est déjà en cours.'"),
    ('olentrix_mpc_santa/server.lua', "'No letters to Santa yet.'", "'Aucune lettre au Père Noël pour l\\'instant.'"),
]


# Map objects removed on request: (resource, model). Model and archetype files deleted, so
# the map's placement of it is simply skipped.
REMOVE_MODELS = [
    ('olentrix_mpc_market', 'xv_w_pickup'),   # red pickup with the Christmas tree (parking)
]


def lua_value(v, indent=1):
    pad = '    ' * indent
    if isinstance(v, dict):
        rows = [f"{pad}{k} = {lua_value(x, indent + 1)}," for k, x in v.items()]
        return '{\n' + '\n'.join(rows) + '\n' + '    ' * (indent - 1) + '}'
    return "'" + str(v).replace('\\', '\\\\').replace("'", "\\'") + "'"


def read(path):
    return open(path, encoding='utf-8').read()


def write(path, data):
    open(path, 'w', encoding='utf-8').write(data)


def patch(out):
    warnings = 0
    for res, funcs in REDIRECT.items():
        root = os.path.join(out, res)
        if not os.path.isdir(root):
            continue
        shutil.copy(os.path.join(HERE, 'olx_ui.lua'), os.path.join(root, 'olx_ui.lua'))
        manifest = os.path.join(root, 'fxmanifest.lua')
        m = read(manifest)
        if "'olx_ui.lua'" not in m:
            m = m.replace("lua54 'yes'", "lua54 'yes'\n\nclient_script 'olx_ui.lua' -- POP: AllSide look", 1)
            write(manifest, m)
        client = os.path.join(root, 'client.lua')
        src = read(client)
        for header, ours in funcs:
            if header not in src:
                print(f'  ! {res}: {header} not found, skipped')
                warnings += 1
                continue
            name = header.split('(')[0].replace('local function ', '')
            src = src.replace(header, ours + '\n' + header.replace(name, '_olx_old_' + name, 1), 1)
        write(client, src)

    for res, texts in TEXT.items():
        cfg = os.path.join(out, res, 'config.lua')
        if not os.path.exists(cfg):
            continue
        lines = ['', '-- POP: French texts (AllSide)', 'do', '    local fr = ' + lua_value(texts, 2),
                 '    for k, v in pairs(fr) do Config.Text[k] = v end', 'end']
        if res == 'olentrix_mpc_santa':
            for key, labels in POSES.items():
                for i, label in enumerate(labels, 1):
                    lines.append(f"if Config.{key} and Config.{key}[{i}] then Config.{key}[{i}].label = {lua_value(label)} end")
        write(cfg, read(cfg) + '\n'.join(lines) + '\n')

    for res, model in REMOVE_MODELS:
        root = os.path.join(out, res)
        if not os.path.isdir(root):
            continue
        for ext in ('.ydr', '.yft', '.ydd', '.ytyp'):
            path = os.path.join(root, 'stream', model + ext)
            if os.path.exists(path):
                os.remove(path)
        manifest = os.path.join(root, 'fxmanifest.lua')
        lines = [l for l in read(manifest).splitlines() if f'stream/{model}.ytyp' not in l]
        write(manifest, '\n'.join(lines) + '\n')

    for rel, old, new in REPLACE:
        path = os.path.join(out, rel)
        if not os.path.exists(path):
            continue
        src = read(path)
        if old not in src:
            print(f'  ! {rel}: text not found, skipped: {old[:50]}')
            warnings += 1
            continue
        write(path, src.replace(old, new))
    print('AllSide UI + French: done' + (f' ({warnings} skipped)' if warnings else ''))
