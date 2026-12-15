-- Hammer & Dust : scan complet de l'hôtel des ventes (C_AuctionHouse.ReplicateItems), sans gel.
-- Codeur 1 (moteur). Lecture puis agrégation par clé dans une tâche découpée "scan".
local ADDON, MP = ...

local Scan = {}
MP.Scan = Scan

local floor, max = math.floor, math.max
local tonumber, tostring, type, pairs = tonumber, tostring, type, pairs
local strfind, format = string.find, string.format
local tsort = table.sort

local COOLDOWN = 15 * 60     -- s entre deux scans complets : limite du serveur, commune à tout le compte
local MARGIN = 5             -- s ajoutées au compte à rebours (le serveur reçoit la demande après nous)
local TIMEOUT = 120          -- s sans aucune annonce reçue avant d'abandonner
local HARD_LIMIT = 300       -- s au plus, même si des annonces arrivent encore
local STABLE = 6             -- contrôles de suite (un par seconde) sans changement : la liste est complète
local STABLE_FIRST = 10      -- idem tant qu'on ne connaît pas la taille habituelle de l'HV
local STABLE_SMALL = 20      -- idem si la liste est bien plus petite qu'au dernier scan : sans doute un début
local RESTARTS = 3           -- relectures au plus si la liste rétrécit pendant la lecture
local BUDGET = 24            -- ms par image pendant le scan (quelques secondes), au lieu du réglage général
local BUDGET_LOW = 14        -- idem si le jeu passe sous 20 images/s
local LOST = 10              -- contrôles de suite à zéro après avoir reçu des annonces : liste vidée
local READY_WAIT = 10        -- s au plus pour que la file de messages de l'HV se libère avant la demande
local LOG_MAX = 20           -- lignes gardées dans HammerAndDustDB.scanLog
local PROGRESS_MS = 100      -- SCAN_PROGRESS au plus ~10/s

-- phase : nil | "wait" (attente serveur) | "read" | "save"
local state = { running = false, waiting = false, phase = nil, token = 0, t0 = 0, waited = 0, count = 0 }
local lastSeen = 0    -- dernier nombre d'annonces vu (repère une liste remplie par un autre addon)

local function api()
    local AH = C_AuctionHouse
    if AH and AH.ReplicateItems and AH.GetNumReplicateItems and AH.GetReplicateItemInfo then return AH end
    return nil
end

function Scan:IsRunning() return state.running end
function Scan:GetPhase() return state.phase end

-- attente en cours : secondes écoulées, annonces déjà reçues (nil hors attente)
function Scan:WaitInfo()
    if state.phase ~= "wait" then return nil end
    return state.waited, state.count
end

local function numReplicate()
    local AH = api()
    local ok, n = pcall(AH and AH.GetNumReplicateItems or function() return 0 end)
    return ok and tonumber(n) or 0
end

-- petit journal (SavedVariables) pour comprendre un échec après coup
local function log(text)
    local db = MP.db
    if not db then return end
    if type(db.scanLog) ~= "table" then db.scanLog = {} end
    local t = db.scanLog
    t[#t + 1] = MP.Now() .. " " .. text
    while #t > LOG_MAX do table.remove(t, 1) end
end

------------------------------------------------------------------------
-- 1.4.7 : heure de la dernière demande de scan complet, la nôtre ou celle d'un autre addon.
-- Le serveur compte les 15 min par compte : on la garde dans MP.db (tous personnages et factions).
------------------------------------------------------------------------
local function lastRequest()
    local db = MP.db
    if not db then return 0 end
    if tonumber(db.lastRequest) then return db.lastRequest end
    local last = 0     -- données d'avant la 1.4.7 : dernier scan reçu, toutes factions
    for _, r in pairs(db.realms or {}) do last = max(last, tonumber(r.lastScan) or 0) end
    return last
end

-- une demande faite pendant les 15 min ne repousse pas le délai (le serveur l'ignore)
local function noteRequest()
    if not MP.db then return end
    local now, last = MP.Now(), lastRequest()
    if last <= now and now - last < COOLDOWN then return end
    MP.db.lastRequest = now
    MP:Fire("SCAN_REQUESTED")
end

-- secondes avant le prochain scan autorisé (0 si possible)
function Scan:CooldownLeft()
    local last, now = lastRequest(), MP.Now()
    if last <= 0 or last > now + 60 then return 0 end   -- jamais, ou horloge incohérente
    return max(0, last + COOLDOWN + MARGIN - now)
end

function Scan:CanStart()
    if not api() then return false, "noapi" end
    if MP.testMode then return false, "test" end   -- /hd test : royaume factice jusqu'au /reload
    if state.running then return false, "running" end
    if not MP.ahOpen or not MP.realm then return false, "noah" end
    local left = self:CooldownLeft()
    if left > 0 then return false, "cooldown", left end
    return true
end

------------------------------------------------------------------------
-- Fin / échec
------------------------------------------------------------------------
-- appelé hors de la coroutine (événement, minuterie, commande)
local function fail(reason)
    state.waiting = false
    MP:CancelJob("scan")
    log(format("failed: %s (phase %s, %d s, %d auctions)", tostring(reason), tostring(state.phase), state.waited, state.count))
    local wasSaving = state.phase == "save"
    state.running = false
    state.phase = nil
    state.token = state.token + 1
    MP:Fire("SCAN_FAILED", reason)
    if wasSaving then MP:Fire("DB_UPDATED") end   -- une partie a été écrite
end

------------------------------------------------------------------------
-- Agrégation par clé : min, somme des totaux, qté, {prix -> qté}, nombre d'annonces
------------------------------------------------------------------------
local function addTo(agg, key, unit, count, total, buyout)
    local a = agg[key]
    if not a then
        a = { min = nil, bid = nil, qty = 0, sum = 0, pq = {}, lots = 0 }
        agg[key] = a
    end
    -- 1.4.8 : plus bas = achat immédiat ; un prix de départ d'enchère ne sert que s'il n'y a rien d'autre
    if buyout then
        if not a.min or unit < a.min then a.min = unit end
    elseif not a.bid or unit < a.bid then
        a.bid = unit
    end
    a.qty = a.qty + count
    a.sum = a.sum + total
    a.pq[unit] = (a.pq[unit] or 0) + count
    -- 1.1.2 : Forever ne transmet pas le vendeur dans le scan complet -> champ « sel » = nombre d'annonces
    a.lots = a.lots + 1
end

-- 1.4.8 : on lit dès que les annonces arrivent, et on vérifie PENDANT la lecture que la liste ne bouge plus.
-- Un contrôle compté par seconde au plus : un gel du jeu ne compte que pour un.
local function watch()
    local n = numReplicate()
    if n ~= state.count then
        if n < state.count then state.shrunk = true end   -- vidée ou remplacée, même si elle regrossit ensuite
        state.count, state.stable, state.checkAt = n, 0, GetTime()
        return
    end
    local now = GetTime()
    if now - state.checkAt >= 1 then
        state.checkAt = now
        state.stable = state.stable + 1
    end
end

-- contrôles demandés avant de croire que la liste est complète
local function checksNeeded(n)
    local last = MP.realm and tonumber(MP.realm.lastCount) or 0
    if last <= 0 then return STABLE_FIRST end
    return n < last * 0.7 and STABLE_SMALL or STABLE
end

local function scanBudget()
    local fps = GetFramerate and tonumber(GetFramerate()) or 60
    return max(MP.Budget(), fps < 20 and BUDGET_LOW or BUDGET)
end

------------------------------------------------------------------------
-- Tâche de scan (tourne dans une coroutine MP:RunJob)
------------------------------------------------------------------------
local function scanJob()
    local AH = C_AuctionHouse
    local getInfo, getLink = AH.GetReplicateItemInfo, AH.GetReplicateItemLink
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local n = tonumber(AH.GetNumReplicateItems()) or 0
    local names = MP.db.names
    local realm = MP.realm
    local agg = {}
    local baseKeys = {}    -- [itemID] = "itemID"
    local equip = {}       -- [itemID] = arme/armure ?
    local linkKeys = {}    -- [lien] = variante | false
    local auctions = 0
    local lastFire = debugprofilestop()

    -- 1) lecture : index 0 à n-1
    state.phase = "read"
    MP:Fire("SCAN_PROGRESS", 0, n, "read")
    local i, restarts, readDone = 0, 0, nil
    while true do
        if not MP.ahOpen then return "closed" end
        -- tout est lu : la liste a-t-elle bougé ? est-elle stable depuis assez longtemps ?
        while i >= n do
            watch()
            local now = state.count
            if state.shrunk then       -- liste vidée ou remplacée : ce qu'on a lu ne vaut plus rien
                if now > 0 then
                    restarts = restarts + 1
                    if restarts > RESTARTS then return "lost" end
                    agg, auctions, i, n = {}, 0, 0, now
                    state.shrunk = false
                elseif state.stable >= LOST then
                    return "lost"
                end
            elseif now > n then
                n = now                -- un paquet de plus : on lit la suite
            elseif state.stable >= checksNeeded(n) then
                break
            end
            if i >= n then
                readDone = readDone or GetTime()
                if GetTime() - state.tRequest >= HARD_LIMIT then return "timeout" end
                coroutine.yield()
                if not MP.ahOpen then return "closed" end
            else
                readDone = nil
            end
        end
        if i >= n then break end
        local name, _, count, _, _, _, _, minBid, _, buyout, _, _, _, _, _, _, itemID = getInfo(i)
        count = tonumber(count) or 0
        if itemID and count > 0 then
            buyout = tonumber(buyout) or 0
            minBid = tonumber(minBid) or 0
            local total = (buyout > 0) and buyout or minBid   -- enchère seule : gardée (prix de départ)
            if total > 0 then
                local unit = floor(total / count + 0.5)
                if unit < 1 then unit = 1 end
                auctions = auctions + 1
                local base = baseKeys[itemID]
                if not base then
                    base = tostring(itemID)
                    baseKeys[itemID] = base
                end
                addTo(agg, base, unit, count, total, buyout > 0)

                -- variante (suffixe / bonus) : seulement pour armes et armures
                local isEq = equip[itemID]
                if isEq == nil then
                    isEq = true   -- sans GetItemInfoInstant : on regarde le lien
                    if getInstant then
                        local _, _, _, _, _, classID = getInstant(itemID)
                        isEq = (classID == 2 or classID == 4)
                    end
                    equip[itemID] = isEq
                end
                if isEq and getLink then
                    local link = getLink(i)
                    if link then
                        local variant = linkKeys[link]
                        if variant == nil then
                            local _, v = MP.DB:KeyFromLink(link)
                            variant = v or false
                            linkKeys[link] = variant
                        end
                        if variant then addTo(agg, variant, unit, count, total, buyout > 0) end
                    end
                end

                if type(name) == "string" and name ~= "" and names[itemID] ~= name then
                    names[itemID] = name
                end
            end
        end
        if i % 25 == 0 then
            MP.Yield()
            watch()
            if state.shrunk then i = n end     -- inutile de finir : on repart de zéro
            local t = debugprofilestop()
            if t - lastFire >= PROGRESS_MS then
                lastFire = t
                MP:Fire("SCAN_PROGRESS", i < n and i + 1 or n, n, "read")
            end
        end
        i = i + 1
    end
    lastSeen = n
    readDone = readDone or GetTime()
    local saveFrom = GetTime()
    MP:Fire("SCAN_PROGRESS", n, n, "read")

    -- 2) enregistrement : l'HV peut être fermé, les données sont déjà lues
    state.phase = "save"
    local keys, nk = {}, 0
    for key in pairs(agg) do
        nk = nk + 1
        keys[nk] = key
    end
    local day = MP.DayOf(state.dataAt)
    local items = 0
    local skipped, firstErr = 0, nil
    local prices, prevN = {}, 0
    lastFire = debugprofilestop()
    MP:Fire("SCAN_PROGRESS", 0, nk, "save")
    for k = 1, nk do
        local key = keys[k]
        local a = agg[key]
        agg[key] = nil
        -- médiane pondérée par la quantité : prix distincts triés, cumul des quantités
        local np = 0
        for p in pairs(a.pq) do
            np = np + 1
            prices[np] = p
        end
        for j = np + 1, prevN do prices[j] = nil end
        prevN = np
        tsort(prices)
        local half = a.qty / 2
        local cum, med = 0, prices[np]
        for j = 1, np do
            cum = cum + a.pq[prices[j]]
            if cum >= half then
                med = prices[j]
                break
            end
        end
        -- 1.4.11 : un objet impossible à enregistrer est sauté, il ne fait plus perdre tout le scan
        local ok, err = pcall(MP.DB.Write, MP.DB, key, {
            day = day, min = a.min or a.bid, med = med, avg = a.sum / a.qty, qty = a.qty, sel = a.lots,
        })
        if not ok then
            skipped = skipped + 1
            firstErr = firstErr or (key .. ": " .. tostring(err))
        end
        if ok and not strfind(key, ":", 1, true) then items = items + 1 end
        if k % 10 == 0 then
            MP.Yield()
            local t = debugprofilestop()
            if t - lastFire >= PROGRESS_MS then
                lastFire = t
                MP:Fire("SCAN_PROGRESS", k, nk, "save")
            end
        end
    end
    if skipped > 0 then
        log(format("save: %d of %d keys skipped, first %s", skipped, nk, firstErr))
        if skipped == nk then error(firstErr, 0) end   -- rien d'enregistré : c'est un vrai échec
        MP.SafeCall(error, firstErr, 0)                -- signalée une fois (BugSack), le scan continue
    end
    -- âge des prix et taille de l'HV : notés seulement quand tout est enregistré
    realm.lastScan = state.dataAt
    realm.lastCount = n
    MP:Fire("SCAN_PROGRESS", nk, nk, "save")
    local now = GetTime()
    log(format("timing: read %.1f s, check %.1f s, save %.1f s (%d keys), %d fps", readDone - state.t0,
        saveFrom - readDone, now - saveFrom, nk, GetFramerate and GetFramerate() or 0))
    return { auctions = auctions, items = items, seconds = now - state.t0 }
end

-- quelques lignes de la liste en mémoire : sert à reconnaître celle du scan précédent
local function sample(n)
    if n <= 0 then return "" end
    local getInfo, s = C_AuctionHouse.GetReplicateItemInfo, ""
    for k = 0, 19 do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = getInfo(floor(k * n / 20))
        s = s .. tostring(itemID) .. "x" .. tostring(count) .. "=" .. tostring(buyout) .. ";"
    end
    return s
end

local function onJobDone(token, ok, res)
    if token ~= state.token then return end   -- annulé entre-temps
    local wasSaving = state.phase == "save"
    state.running = false
    state.phase = nil
    if not ok then
        log("failed: error (" .. tostring(res) .. ")")
        MP:Fire("SCAN_FAILED", "error")
        if wasSaving then MP:Fire("DB_UPDATED") end
        return
    end
    if res == "closed" or res == "lost" or res == "timeout" then
        log("failed: " .. res .. " (phase read)")
        MP:Fire("SCAN_FAILED", res)
        return
    end
    log(format("done: %d auctions", res.auctions))
    MP:Fire("SCAN_DONE", res)
    MP:Fire("DB_UPDATED")
    MP.DB:CompactIfNeeded()
end

------------------------------------------------------------------------
-- 1.4.7 : attente du serveur. L'événement seul ne suffit pas : il peut manquer, et il arrive dès
-- le premier paquet d'annonces. On regarde donc le nombre d'annonces chaque seconde (et à l'événement).
-- 1.4.8 : la lecture part dès que la nouvelle liste est là ; c'est elle qui attend la fin des paquets.
------------------------------------------------------------------------
local function startReading()
    state.waiting = false
    state.dataAt = MP.Now()
    state.stable, state.checkAt, state.shrunk = 0, GetTime(), false
    state.t0 = GetTime()   -- durée affichée = lecture + enregistrement (sans l'attente serveur)
    log(format("receiving: %d auctions after %d s, event %s", state.count, state.waited, state.gotEvent and "yes" or "no"))
    local token = state.token
    state.phase = "read"
    local started = MP:RunJob("scan", scanJob, function(ok, res) onJobDone(token, ok, res) end, scanBudget)
    if not started then fail("running") end
end

-- la nouvelle liste est-elle là ? si oui, la lecture commence
local function arrived()
    local n = numReplicate()
    state.waited = floor(GetTime() - state.tRequest)
    state.count = n
    if n <= 0 then
        if state.before > 0 then state.fresh = true end   -- ancienne liste vidée : la suite sera la nouvelle
        return false
    end
    -- liste du scan précédent : même nombre et mêmes lignes, ce n'est PAS la réponse, événement ou non
    if not state.fresh and (n ~= state.before or (state.gotEvent and sample(n) ~= state.sample)) then
        state.fresh = true
    end
    if not state.fresh then return false end
    lastSeen = n
    startReading()
    return true
end

local function tick(token)
    if token ~= state.token or not state.waiting then return end
    if arrived() then return end
    if state.waited >= TIMEOUT then return fail("timeout") end
    MP:Fire("SCAN_WAIT", state.waited, 0)
    C_Timer.After(1, function() tick(token) end)
end

-- envoie la demande (dès que la file de messages de l'HV est libre, sinon après READY_WAIT secondes)
local function request(token, tries)
    if token ~= state.token or not state.waiting then return end
    local AH = C_AuctionHouse
    if tries < READY_WAIT and AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
        C_Timer.After(0.25, function() request(token, tries + 0.25) end)
        return
    end
    -- un autre addon a pu scanner pendant qu'on attendait
    if Scan:CooldownLeft() > 0 then return fail("busy") end
    state.before = numReplicate()
    state.count = state.before
    state.sample = sample(state.before)
    state.fresh, state.gotEvent = false, false
    state.tRequest = GetTime()
    state.requesting = true
    -- SafeCall signale l'erreur éventuelle ; on ne reste pas bloqué en « running »
    local ok = MP.SafeCall(AH.ReplicateItems)
    state.requesting = false
    if token ~= state.token then return end
    if not ok then return fail("error") end
    noteRequest()      -- comptée même sans réponse
    log(format("requested by Hammer & Dust (list had %d, queue wait %.1f s)", state.before, tries))
    C_Timer.After(1, function() tick(token) end)
end

MP:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE", function()
    local n = numReplicate()
    if state.waiting and state.tRequest then
        state.gotEvent = true
        arrived()          -- sans attendre le prochain contrôle
        return
    end
    -- liste remplie par un addon dont on n'a pas vu la demande (il a gardé la fonction d'origine)
    if (state.waiting or not state.running) and n > 0 and n ~= lastSeen then noteRequest() end
    lastSeen = n
end)

-- demandes des autres addons : on note l'heure, rien d'autre
if hooksecurefunc and api() then
    hooksecurefunc(C_AuctionHouse, "ReplicateItems", function()
        if state.requesting then return end
        local stack = debugstack and debugstack(2) or ""
        local who
        for name in tostring(stack):gmatch("AddOns[/\\]([^/\\%]]+)") do
            if name ~= ADDON then who = name; break end
        end
        noteRequest()
        log("requested by " .. (who or "another addon"))
    end)
end

------------------------------------------------------------------------
-- Commandes
------------------------------------------------------------------------
function Scan:Start()
    local ok, reason, left = self:CanStart()
    if not ok then return false, reason, left end
    state.running = true
    state.waiting = true
    state.phase = "wait"
    state.token = state.token + 1
    state.t0 = GetTime()
    state.waited, state.count, state.tRequest = 0, 0, nil
    local token = state.token
    MP:Fire("SCAN_START")
    request(token, 0)
    if state.token ~= token then return false, "error" end
    return true
end

-- pendant l'enregistrement, on n'arrête plus : les prix seraient à moitié écrits (force : effacement, mode test)
function Scan:Cancel(force)
    if not state.running or (state.phase == "save" and not force) then return end
    fail("cancel")
end

-- texte lisible d'une raison (CanStart / SCAN_FAILED)
function Scan:ReasonText(reason, secondsLeft)
    local L = MP.L
    if reason == "noah" then return L["Ouvrez l'hôtel des ventes."] end
    if reason == "running" then return L["Scan déjà en cours."] end
    if reason == "test" then return L["Mode test actif : scan désactivé jusqu'au /reload."] end
    if reason == "noapi" then return L["Scan complet indisponible sur ce client."] end
    if reason == "timeout" then return L["Pas de réponse du serveur."] end
    if reason == "lost" then return L["La liste a été vidée pendant la lecture (un autre addon a relancé un scan)."] end
    if reason == "busy" then return L["Un autre addon vient de lancer un scan complet."] end
    if reason == "closed" then return L["Hôtel des ventes fermé pendant le scan."] end
    if reason == "cancel" then return L["Scan annulé."] end
    if reason == "error" then return L["Erreur pendant le scan."] end
    if reason == "cooldown" then
        local s = floor(tonumber(secondsLeft) or self:CooldownLeft())
        if s >= 60 then
            return format(L["Prochain scan possible dans %d min."], floor((s + 59) / 60))
        end
        return format(L["Prochain scan possible dans %d s."], max(1, s))
    end
    return tostring(reason or "")
end

------------------------------------------------------------------------
-- HV fermé pendant l'attente ou la lecture -> échec ; auto-scan à l'ouverture
------------------------------------------------------------------------
MP:On("AH_CLOSED", function()
    if state.running and (state.phase == "wait" or state.phase == "read") then fail("closed") end
end)

-- secondes depuis le dernier scan reçu, nil si jamais
function Scan:LastScanAge()
    local r = MP.realm
    local t = r and tonumber(r.lastScan) or 0
    if t <= 0 then return nil end
    return max(0, MP.Now() - t)
end

-- rappel si les données sont vieilles (SCAN_REMINDER + un seul message chat par session)
local reminded = false
local function remind()
    if not MP.ahOpen or MP.testMode or state.running then return end
    local hours = tonumber(MP.settings and MP.settings.remindScanHours) or 24
    local age = Scan:LastScanAge()
    if age and age <= hours * 3600 then return end
    MP:Fire("SCAN_REMINDER", age)
    if reminded then return end
    reminded = true
    if age then
        MP:Print(MP.L["Données de prix vieilles de %d j : clique sur « Scan complet »."],
            floor(age / 86400))
    else
        MP:Print(MP.L["Aucun scan encore : clique sur « Scan complet »."])
    end
end

MP:On("AH_OPEN", function()
    if not (C_Timer and C_Timer.After) then return end
    if MP.settings and MP.settings.autoScan and Scan:CanStart() then
        C_Timer.After(2, function()
            if MP.ahOpen and MP.settings.autoScan and Scan:CanStart() then Scan:Start() end
        end)
        return
    end
    -- image suivante : laisse l'AHBar (créée sur AH_OPEN, chargée après nous) exister d'abord
    C_Timer.After(0, remind)
end)
