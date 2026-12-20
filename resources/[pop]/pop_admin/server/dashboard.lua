-- pop_admin : tableau de bord. Calculé uniquement à la demande d'un staff (aucun thread).
-- luacheck: globals Staff Reports Sanctions Need GetTimeWeatherState

RegisterNetEvent('pop_admin:dash:request', function()
    local src = source
    if not Need(src, 'dashboard') then return end
    if not Staff.Throttle(src, 'dash', 1000) then return end

    local staffOnline, staffOnDuty = Staff.Counts()
    local reportsOpen, reportsClaimed = Reports.Counts()

    local total, started = GetNumResources(), 0
    for i = 0, total - 1 do
        local name = GetResourceByFindIndex(i)
        if name and GetResourceState(name) == 'started' then started = started + 1 end
    end

    TriggerClientEvent('pop_admin:dash:data', src, {
        players = GetNumPlayerIndices(),
        maxPlayers = GetConvarInt('sv_maxclients', 32),
        staffOnline = staffOnline,
        staffOnDuty = staffOnDuty,
        reportsOpen = reportsOpen,
        reportsClaimed = reportsClaimed,
        sanctionsToday = Sanctions.TodayCount(),
        resources = { started = started, total = total },
        time = GetTimeWeatherState(),
        serverTime = os.date('%H:%M'),
        duty = Staff.OnDuty(src),
    })
end)
