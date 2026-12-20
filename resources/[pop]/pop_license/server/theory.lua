-- pop_license : code de la route (QCM). Le serveur tire les questions, garde les bonnes réponses et corrige.

local CHARS = 'abcdefghijklmnopqrstuvwxyz0123456789'

local function token()
    local out = {}
    for i = 1, 16 do
        local n = math.random(1, #CHARS)
        out[i] = CHARS:sub(n, n)
    end
    return table.concat(out)
end

local function shuffled(n)
    local list = {}
    for i = 1, n do list[i] = i end
    for i = n, 2, -1 do
        local j = math.random(1, i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

local function questionById(id)
    for _, q in ipairs(Config.Theory.Questions) do
        if q.id == id then return q end
    end
    return nil
end

Callback.Register('pop_license:startTheory', function(src)
    -- Session restée ouverte (client fermé sans répondre) : expirée après le temps imparti.
    local old = License.Theory[src]
    if old and os.time() - old.startedAt > Config.Theory.TimeLimit + 10 then
        License.Theory[src] = nil
        if License.Busy[src] == 'theory' then License.Busy[src] = nil end
    end

    local identifier, err, args = License.CheckSchool(src, 'theory')
    if not identifier then return false, err, args end

    local paid, account = License.Pay(src, Config.Theory.Price)
    if not paid then return false, account end

    local pool = Config.Theory.Questions
    local count = math.min(Config.Theory.Count, #pool)
    local order = shuffled(#pool)
    local ids, questions = {}, {}
    for i = 1, count do
        local q = pool[order[i]]
        ids[i] = q.id
        questions[i] = { id = q.id, answers = q.answers }
    end

    local session = { token = token(), ids = ids, startedAt = os.time() }
    License.Theory[src] = session
    License.Busy[src] = 'theory'
    return true, { token = session.token, questions = questions, timeLimit = Config.Theory.TimeLimit }
end)

Callback.Register('pop_license:submitTheory', function(src, sentToken, answers)
    local identifier = License.Identifier(src)
    if not identifier then return false, 'error' end
    local session = License.Theory[src]
    if not session or type(sentToken) ~= 'string' or #sentToken ~= 16 or sentToken ~= session.token then
        return false, 'session_expired'
    end
    License.Theory[src] = nil
    if License.Busy[src] == 'theory' then License.Busy[src] = nil end

    local total = #session.ids
    local elapsed = os.time() - session.startedAt
    local result = { passed = false, score = 0, total = total, pass = Config.Theory.Pass }

    if elapsed < total * 2 or elapsed > Config.Theory.TimeLimit + 10 then
        -- Réponse instantanée (script) ou hors délai : échec, aucune correction renvoyée.
        License.SetCooldown(identifier, 'theory')
        License.Notify(src, 'fail_time', 'error')
        TriggerEvent('pop_license:server:examFinished', src, 'theory', false, total, 'fail_time')
        License.Log('log_failed', src, { License.LogField('log_type', L('lic_theory')), License.LogField('log_reason', L('fail_time')) })
        return true, result
    end

    if type(answers) ~= 'table' then answers = {} end
    local score = 0
    for i, id in ipairs(session.ids) do
        local q = questionById(id)
        local n = tonumber(answers[i])
        local a = n and math.tointeger(n)
        if q and a and a >= 1 and a <= q.answers and a == q.correct then
            score = score + 1
        end
    end
    result.score = score
    result.passed = score >= Config.Theory.Pass

    if result.passed then
        License.Grant(src, 'theory')
    else
        License.SetCooldown(identifier, 'theory')
        License.Log('log_failed', src, {
            License.LogField('log_type', L('lic_theory')),
            License.LogField('log_reason', ('%d / %d'):format(score, total)),
        })
    end
    TriggerEvent('pop_license:server:examFinished', src, 'theory', result.passed, total - score, result.passed and 'theory_passed' or 'theory_failed')
    return true, result
end)
