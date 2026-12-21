-- POP: AllSide-look prompts, menus and panels for the Olentrix Christmas map.
-- Injected by tools/olentrix/patch_ui.py into the Olentrix resources at install time (their
-- own native drawing functions are redirected here). Native drawing only: nothing runs unless
-- the map script calls it, and it costs no more than the GTA text it replaces.
-- Look: black translucent blocks, white key caps, bold white text, one pink accent.
-- (Interface style AllSide pour la map de Noël Olentrix.)

OlxUI = {}

local FONT = 0
local PINK = { 245, 120, 147 }
local BLOCK = { 24, 25, 22, 175 }
local SOLID = { 28, 28, 29, 235 }
local MUTED = { 186, 186, 187 }
local GREEN = { 111, 207, 124 }
local OVERTITLE = 'MARCHÉ DE NOËL'

-- GTA input tokens and bracket keys turned into key caps.
local INPUTS = {
    INPUT_CONTEXT = 'E', INPUT_PICKUP = 'E', INPUT_DETONATE = 'G', INPUT_VEH_HEADLIGHT = 'H',
    INPUT_FRONTEND_CANCEL = 'RETOUR', INPUT_FRONTEND_RRIGHT = 'RETOUR', INPUT_JUMP = 'ESPACE',
}
local KEYS = { BACKSPACE = 'RETOUR', SPACE = 'ESPACE', ENTER = 'ENTRÉE', ESC = 'ÉCHAP' }

local function rect(x, y, w, h, c, a)
    DrawRect(x, y, w, h, c[1], c[2], c[3], a or c[4] or 255)
end

local function width(text, scale)
    SetTextFont(FONT)
    SetTextScale(0.0, scale)
    BeginTextCommandGetWidth('STRING')
    AddTextComponentSubstringPlayerName(text)
    return EndTextCommandGetWidth(true)
end

local function text(str, x, y, scale, c, align, wrap)
    SetTextFont(FONT)
    SetTextScale(0.0, scale)
    SetTextColour(c[1], c[2], c[3], c[4] or 255)
    if align == 'centre' then
        SetTextCentre(true)
    elseif align == 'right' then
        SetTextJustification(2)
        SetTextWrap(0.0, x)
        x = 0.0
    end
    if wrap then SetTextWrap(wrap[1], wrap[2]) end
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(str)
    EndTextCommandDisplayText(x, y)
end

local function lineHeight(scale)
    return GetRenderedCharacterHeight(scale, FONT)
end

-- "Press ~INPUT_CONTEXT~ to ride" / "[E] Sit" -> { {key='E'}, {text='...'} }
local function parse(str)
    str = tostring(str or ''):gsub('~[rgbywosph]~', ''):gsub('~s~', '')
    local parts = {}
    local pos = 1
    while pos <= #str do
        local s1, e1, input = str:find('~([%w_]+)~', pos)
        local s2, e2, key = str:find('%[([^%]]+)%]', pos)
        local s, e, cap
        if s1 and (not s2 or s1 < s2) then
            s, e, cap = s1, e1, INPUTS[input] or input:gsub('^INPUT_', '')
        elseif s2 then
            s, e, cap = s2, e2, KEYS[key:upper()] or key:upper()
        end
        if not s then
            parts[#parts + 1] = { text = str:sub(pos) }
            break
        end
        if s > pos then parts[#parts + 1] = { text = str:sub(pos, s - 1) } end
        parts[#parts + 1] = { key = cap }
        pos = e + 1
    end
    local out = {}
    for _, p in ipairs(parts) do
        if p.key then
            out[#out + 1] = p
        else
            local t = p.text:gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
            if t ~= '' then out[#out + 1] = { text = t } end
        end
    end
    return out
end

local PILL_SCALE, KEY_SCALE = 0.36, 0.3

-- One line "key caps + text" in a dark pill, centred on (cx, cy).
local function pill(str, cx, cy)
    local parts = parse(str)
    if #parts == 0 then return end
    local gap, padX, keyPad = 0.006, 0.009, 0.005
    local total = padX * 2
    for i, p in ipairs(parts) do
        p.w = p.key and (width(p.key, KEY_SCALE) + keyPad * 2) or width(p.text, PILL_SCALE)
        total = total + p.w + (i > 1 and gap or 0)
    end
    local h = lineHeight(PILL_SCALE) + 0.016
    rect(cx, cy, total, h, SOLID)
    local x = cx - total / 2 + padX
    for i, p in ipairs(parts) do
        if i > 1 then x = x + gap end
        if p.key then
            local kh = lineHeight(KEY_SCALE) + 0.008
            rect(x + p.w / 2, cy, p.w, kh, { 255, 255, 255, 245 })
            text(p.key, x + p.w / 2, cy - lineHeight(KEY_SCALE) / 2 - 0.002, KEY_SCALE, { 17, 17, 17 }, 'centre')
        else
            text(p.text, x, cy - lineHeight(PILL_SCALE) / 2 - 0.003, PILL_SCALE, { 255, 255, 255 })
        end
        x = x + p.w
    end
end

--- Help text (was the GTA help box): bottom centre pill.
function OlxUI.Help(str)
    pill(str, 0.5, 0.885)
end

--- Prompt above a world point (was GTA 3D text).
function OlxUI.Prompt3D(str, point)
    local visible, x, y = GetScreenCoordFromWorldCoord(point.x, point.y, point.z)
    if visible then pill(str, x, y) end
end

local function header(x, top, w, title)
    local h1, h2 = lineHeight(0.24), lineHeight(0.42)
    local h = h1 + h2 + 0.026
    rect(x, top + h / 2, w, h, SOLID)
    local left = x - w / 2 + 0.011
    text(OVERTITLE, left, top + 0.008, 0.24, MUTED)
    text(title, left, top + 0.008 + h1 + 0.002, 0.42, { 255, 255, 255 })
    rect(left + 0.012, top + h - 0.004, 0.024, 0.003, PINK)
    return top + h + 0.003
end

--- Choice list (was the Santa menu): right side, selected row solid with a pink bar.
function OlxUI.Menu(title, items, index, hint)
    local x, w = 0.84, 0.25
    local top = header(x, 0.26, w, title)
    local left = x - w / 2 + 0.013
    for i, item in ipairs(items) do
        local sel = i == index
        local h = item.desc and 0.056 or 0.036
        rect(x, top + h / 2, w, h, sel and SOLID or BLOCK)
        if sel then rect(x - w / 2 + 0.0015, top + h / 2, 0.003, h, PINK) end
        text(item.label, left, top + 0.007, 0.34, sel and { 255, 255, 255 } or { 225, 225, 225 })
        if item.desc then text(item.desc, left, top + 0.031, 0.27, MUTED) end
        top = top + h + 0.003
    end
    if hint then
        rect(x, top + 0.016, w, 0.032, SOLID)
        text(hint, x, top + 0.006, 0.26, MUTED, 'centre')
    end
end

local STATES = {
    current = { bg = SOLID, fg = { 255, 255, 255 }, bar = true },
    todo = { bg = BLOCK, fg = { 225, 225, 225 } },
    done = { bg = BLOCK, fg = MUTED },
    note = { bg = BLOCK, fg = { 255, 255, 255 } },
    warn = { bg = SOLID, fg = PINK, bar = true },
}

local function keyCap(label, right, cy)
    local cap = parse(label)[1]
    if not cap then return end
    local str = cap.key or cap.text
    local w = width(str, KEY_SCALE) + 0.01
    rect(right - w / 2, cy, w, lineHeight(KEY_SCALE) + 0.008, { 255, 255, 255, 245 })
    text(str, right - w / 2, cy - lineHeight(KEY_SCALE) / 2 - 0.002, KEY_SCALE, { 17, 17, 17 }, 'centre')
end

--- Step list (was the Santa grotto panel): bottom centre.
function OlxUI.Panel(title, rows, doneText)
    local x, w, rowH = 0.5, 0.3, 0.036
    local h1, h2 = lineHeight(0.24), lineHeight(0.42)
    local headH = h1 + h2 + 0.026
    local top = 0.9 - headH - (rowH + 0.003) * #rows
    top = header(x, top, w, title)
    local left, right = x - w / 2 + 0.013, x + w / 2 - 0.009
    for _, r in ipairs(rows) do
        local s = STATES[r.state] or STATES.todo
        local cy = top + rowH / 2
        rect(x, cy, w, rowH, s.bg)
        if s.bar then rect(x - w / 2 + 0.0015, cy, 0.003, rowH, PINK) end
        text(r.text, left, cy - lineHeight(0.32) / 2 - 0.003, 0.32, s.fg)
        if r.state == 'done' then
            text(doneText or '', right, cy - lineHeight(0.3) / 2 - 0.003, 0.3, GREEN, 'right')
        elseif r.key then
            keyCap(r.key, right, cy)
        end
        top = top + rowH + 0.003
    end
end

--- Thank-you card (was the Santa card): bottom centre.
function OlxUI.Card(title, body)
    local x, w = 0.5, 0.34
    local top = header(x, 0.69, w, title)
    local bodyH = 0.075
    rect(x, top + bodyH / 2, w, bodyH, BLOCK)
    text(body, x, top + 0.01, 0.32, { 255, 255, 255 }, 'centre', { x - w / 2 + 0.014, x + w / 2 - 0.014 })
end

--- Notification (was the GTA feed): Unbbound, else pop_notify, else the GTA feed.
function OlxUI.Notify(msg, kind)
    kind = kind or 'info'
    if GetResourceState('unbbound') == 'started' and pcall(function()
        exports.unbbound:Notify(msg, kind)
    end) then return end
    if GetResourceState('pop_notify') == 'started' and pcall(function()
        exports.pop_notify:ShowNotify({ message = msg, type = kind, duration = 5000 })
    end) then return end
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, false)
end
