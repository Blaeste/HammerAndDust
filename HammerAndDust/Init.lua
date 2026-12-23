-- Hammer & Dust : noyau commun (écrit par le leader, interfaces figées dans SPEC.md).
-- Chargé en premier. Fournit : langue, événements, messages internes, base sauvegardée,
-- utilitaires (argent, jours, clé royaume) et le moteur de tâches découpées (MP:RunJob / MP.Yield).
local ADDON, MP = ...
_G.HammerAndDust = MP

MP.name = ADDON
MP.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"

-- Forever : le client se présente comme « mainline » mais sa version commence par 1.60.
local buildVersion = GetBuildInfo()
MP.IsForever = type(buildVersion) == "string" and buildVersion:match("^1%.60%.") ~= nil

------------------------------------------------------------------------
-- Langue : les clés sont le texte FRANÇAIS, les traductions anglaises
-- sont dans Locales\enUS_*.lua (MP.L_EN["Texte français"] = "English text").
-- Clé sans traduction : affichée telle quelle, jamais d'erreur ni de texte vide.
------------------------------------------------------------------------
local EN = {}
MP.L_EN = EN

function MP.ResolveLang(lang)
    if lang == "fr" or lang == "en" then return lang end
    return GetLocale() == "frFR" and "fr" or "en"
end
MP.lang = MP.ResolveLang("auto")

MP.L = setmetatable({}, {
    __index = function(_, k)
        if MP.lang == "en" then return EN[k] or k end
        return k
    end,
    __newindex = function() error(ADDON .. ": MP.L est en lecture seule, écris dans MP.L_EN", 2) end,
})

------------------------------------------------------------------------
-- Appel protégé qui SIGNALE l'erreur (geterrorhandler → !ErrorLog/BugSack)
-- au lieu de la cacher, et laisse les autres gestionnaires tourner.
------------------------------------------------------------------------
local function report(err) local h = geterrorhandler(); if h then h(err) end; return err end
function MP.SafeCall(fn, ...)
    return xpcall(fn, report, ...)
end

------------------------------------------------------------------------
-- Événements WoW : plusieurs gestionnaires par événement.
-- MP:RegisterEvent("EVENT", fn)  fn(event, ...)   ;  MP:UnregisterEvent("EVENT", fn)
------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

function MP:RegisterEvent(event, fn)
    local list = eventHandlers[event]
    if not list then
        list = {}
        eventHandlers[event] = list
        pcall(eventFrame.RegisterEvent, eventFrame, event) -- un événement absent sur ce client ne doit pas planter
    end
    for i = 1, #list do if list[i] == fn then return end end
    list[#list + 1] = fn
end

function MP:UnregisterEvent(event, fn)
    local list = eventHandlers[event]
    if not list then return end
    for i = #list, 1, -1 do if list[i] == fn then table.remove(list, i) end end
    if #list == 0 then
        eventHandlers[event] = nil
        pcall(eventFrame.UnregisterEvent, eventFrame, event)
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    -- copie : un gestionnaire peut se désinscrire pendant l'appel
    local n = #list
    local copy = {}
    for i = 1, n do copy[i] = list[i] end
    for i = 1, n do MP.SafeCall(copy[i], event, ...) end
end)

------------------------------------------------------------------------
-- Messages internes : MP:On("MSG", fn) ; MP:Fire("MSG", ...) ; MP:Off("MSG", fn)
-- Messages définis dans SPEC.md (READY, SCAN_*, DB_UPDATED, AH_OPEN, AH_CLOSED, ...)
------------------------------------------------------------------------
local messages = {}
function MP:On(msg, fn)
    local list = messages[msg]
    if not list then list = {}; messages[msg] = list end
    list[#list + 1] = fn
end
function MP:Off(msg, fn)
    local list = messages[msg]
    if not list then return end
    for i = #list, 1, -1 do if list[i] == fn then table.remove(list, i) end end
end
function MP:Fire(msg, ...)
    local list = messages[msg]
    if not list then return end
    local n = #list
    local copy = {}
    for i = 1, n do copy[i] = list[i] end
    for i = 1, n do MP.SafeCall(copy[i], ...) end
end

------------------------------------------------------------------------
-- Tâches découpées (coroutines) : aucune image ne dépasse le budget.
-- MP:RunJob(name, fn, onDone, budget)  -- budget : fonction facultative -> ms par image pour cette tâche
--                              -- fn() tourne dans une coroutine ; elle appelle MP.Yield()
--                                  souvent (ex. toutes les 50 lignes) ; Yield ne rend la main
--                                  que si le budget de l'image est dépassé.
-- MP:IsJobRunning(name) ; MP:CancelJob(name)
-- onDone(ok, errOrResult) est appelé à la fin (ok=false si erreur, l'erreur est aussi signalée).
------------------------------------------------------------------------
local jobs = {}          -- ordre d'exécution
local jobsByName = {}
local frameStart = 0
local jobBudget = nil    -- budget de la tâche en cours d'exécution (nil = réglage général)
local jobFrame = CreateFrame("Frame")
jobFrame:Hide()

function MP.Budget()
    return (MP.settings and MP.settings.budgetMs) or 8
end

function MP.Yield()
    local co, isMain = coroutine.running()
    if not co or isMain then return end
    if debugprofilestop() - frameStart >= (jobBudget or MP.Budget()) then
        coroutine.yield()
    end
end

local function finishJob(job, ok, res)
    jobsByName[job.name] = nil
    for i = #jobs, 1, -1 do if jobs[i] == job then table.remove(jobs, i) end end
    if not ok then report(res) end
    if job.onDone then MP.SafeCall(job.onDone, ok, res) end
end

jobFrame:SetScript("OnUpdate", function()
    frameStart = debugprofilestop()
    local i = 1
    while i <= #jobs do
        local job = jobs[i]
        jobBudget = job.budget and job.budget() or nil
        local ok, res = coroutine.resume(job.co)
        jobBudget = nil
        if not ok then
            finishJob(job, false, res)
        elseif coroutine.status(job.co) == "dead" then
            finishJob(job, true, res)
        else
            i = i + 1
        end
        if debugprofilestop() - frameStart >= MP.Budget() then break end
    end
    if #jobs == 0 then jobFrame:Hide() end
end)

function MP:RunJob(name, fn, onDone, budget)
    if jobsByName[name] then return false end
    local job = { name = name, co = coroutine.create(fn), onDone = onDone, budget = budget }
    jobsByName[name] = job
    jobs[#jobs + 1] = job
    jobFrame:Show()
    return true
end

function MP:IsJobRunning(name) return jobsByName[name] ~= nil end

function MP:CancelJob(name)
    local job = jobsByName[name]
    if not job then return end
    jobsByName[name] = nil
    for i = #jobs, 1, -1 do if jobs[i] == job then table.remove(jobs, i) end end
    if #jobs == 0 then jobFrame:Hide() end
end

------------------------------------------------------------------------
-- Utilitaires
------------------------------------------------------------------------
local now = GetServerTime or time
function MP.Now() return now() end
-- numéro de jour (UTC), entier : sert de clé dans l'historique
function MP.DayOf(ts) return math.floor((ts or now()) / 86400) end
function MP.Today() return MP.DayOf(now()) end

-- clé royaume + faction : sur Forever l'hôtel des ventes est séparé par faction
function MP.RealmKey()
    -- Forever renvoie un nom de royaume vide : repli sur le nom normalisé puis « Forever »
    local realm = GetRealmName()
    if type(realm) ~= "string" or realm == "" then
        realm = GetNormalizedRealmName and GetNormalizedRealmName() or nil
    end
    if type(realm) ~= "string" or realm == "" then realm = "Forever" end
    local faction = UnitFactionGroup("player") or "Neutral"
    return realm .. "-" .. faction
end

function MP.ItemIDFromLink(link)
    if type(link) == "number" then return link end
    if type(link) ~= "string" then return nil end
    local id = link:match("item:(%d+)")
    if id then return tonumber(id) end
    return tonumber(link)
end

-- 1234567 -> "123[or] 45[argent] 67[cuivre]" avec les icônes de pièces du jeu (taille = hauteur du texte).
-- Les chiffres n'ont pas de code couleur : ils prennent la couleur du texte autour (ex. valeur gagnante en vert).
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
-- 1234567 -> "1,234,567" ; 1.4.11 : au-delà de 32 bits, sans passer par la fonction du jeu
function MP.BreakNumber(n)
    if BreakUpLargeNumbers and n > -2147483648 and n < 2147483648 then return BreakUpLargeNumbers(n) end
    return string.format("%.0f", n)
end

function MP.FormatMoney(copper, short)
    if not copper then return "-" end
    copper = math.floor(copper + 0.5)
    local neg = copper < 0
    if neg then copper = -copper end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = MP.BreakNumber(g) .. GOLD end
    if s > 0 and not (short and g >= 100) then parts[#parts + 1] = s .. SILVER end
    if (c > 0 and not (short and g > 0)) or #parts == 0 then parts[#parts + 1] = c .. COPPER end
    local out = table.concat(parts, " ")
    return neg and ("-" .. out) or out
end

-- 950 -> "950" ; 3842 -> "3.8k" ; 38420 -> "38k" ; 1250000 -> "1.3M" (quantités, annonces)
function MP.FormatCount(n)
    n = tonumber(n)
    if not n then return "-" end
    n = math.floor(n + 0.5)
    if n < 1000 then return tostring(n) end
    if n < 10000 then return (string.format("%.1fk", n / 1000):gsub("%.0k", "k")) end
    if n < 1000000 then return string.format("%dk", math.floor(n / 1000 + 0.5)) end
    return (string.format("%.1fM", n / 1000000):gsub("%.0M", "M"))
end

-- "+12.5 %" vert / "-3.0 %" rouge / "—"
function MP.FormatPct(p)
    if not p then return "|cff808080-|r" end
    local color = p > 0.5 and "|cff40ff40" or (p < -0.5 and "|cffff4040" or "|cffc0c0c0")
    return string.format("%s%+.1f %%|r", color, p)
end

-- 1.4.1 : objets exclus (« jamais vendre »), liste commune à l'onglet Sacs et à la fenêtre du marchand
function MP.IsExcluded(id)
    local t = MP.db and MP.db.neverSell
    return (t and id and t[id]) and true or false
end

function MP.SetExcluded(id, on)
    if not (MP.db and id) then return end
    MP.db.neverSell = MP.db.neverSell or {}
    MP.db.neverSell[id] = on and true or nil
    MP:Fire("EXCLUDE_CHANGED", id, on and true or false)
end

-- 1.4.0 : sacs à lire = sac à dos + sacs équipés + sac de réactifs (s'il existe et a des emplacements)
function MP.BagIDs()
    local ids = {}
    for b = 0, (NUM_BAG_SLOTS or 4) do ids[#ids + 1] = b end
    local rb = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
    if rb > (NUM_BAG_SLOTS or 4) and C_Container and C_Container.GetContainerNumSlots
        and (C_Container.GetContainerNumSlots(rb) or 0) > 0 then
        ids[#ids + 1] = rb
    end
    return ids
end

function MP:Print(msg, ...)
    if select("#", ...) > 0 then msg = string.format(msg, ...) end
    print("|cff33ccffHammer & Dust|r: " .. tostring(msg))
end

------------------------------------------------------------------------
-- Base sauvegardée (voir SPEC.md §Données)
------------------------------------------------------------------------
MP.defaults = {
    lang = "auto",          -- "auto" | "fr" | "en" (appliqué au /reload)
    autoScan = false,       -- lancer un scan complet à l'ouverture de l'HV si possible
    budgetMs = 8,           -- budget CPU par image pour les tâches découpées
    tooltip = true,         -- ligne de prix dans les infobulles
    tooltipDE = true,       -- ligne de désenchantement dans les infobulles
    deDetailShift = true,   -- détail des matériaux en maintenant Maj
    -- contenu des infobulles, case par case (sous « tooltip » : 5 premières ; sous « tooltipDE » : 3 dernières)
    tipKey = "always",      -- quand afficher : "always" | "shift" | "ctrl" | "alt" (touche maintenue)
    tipMedian = true,       -- médiane entre parenthèses
    tipQty = true,          -- quantité en vente et nombre d'annonces
    tipTrend = true,        -- tendance sur 7 jours
    tipFresh = true,        -- fraîcheur du prix
    tipStack = true,        -- total de la pile
    tipCompare = true,      -- Marchand / HV / Désench.
    tipBest = true,         -- ligne « Meilleur »
    tipWarn = true,         -- avertissements
    maShort = 3,            -- moyenne mobile courte (jours)
    maLong = 14,            -- moyenne mobile longue (jours)
    keepDaily = 14,         -- jours gardés au détail, ensuite regroupés par semaine
    keepDays = 90,          -- au-delà : supprimé
    staleDays = 3,          -- prix plus vieux que ça : « périmé » (rouge) ; 1 < âge <= staleDays : « vieux » (jaune)
    remindScanHours = 24,   -- rappel à l'ouverture de l'HV si le dernier scan est plus vieux
    ahCut = 0.05,           -- commission de l'HV retirée du prix de vente (prix net)
    dockInAH = true,        -- onglet Hammer & Dust dans la fenêtre de l'HV
    merchantWindow = true,
    ahOpenBags = true,      -- 1.4.6 : à l'ouverture de l'HV, aller directement sur Hammer & Dust > Sacs
    postDuration = 2,       -- 1.4.0 : durée de mise en vente (1 = courte, 2 = moyenne, 3 = longue ; heures selon le jeu)  -- 1.2.0 : fenêtre collée au marchand (vendre / désenchanter)
    hideSellPrice = true,
    shortTradeTimer = true, -- raccourcit le texte bleu « You may trade this item with players... »   -- retire la ligne « Prix de vente » du jeu (doublon de « Marchand »)
    ignoreGrey = true,      -- objets gris (camelote) : ni infobulle Hammer & Dust, ni liste des sacs
    minGain = 1000,         -- écart minimum (cuivre) pour préférer l'HV ou le désenchantement au marchand
    warnNoData = true,      -- avertir quand un objet vendable n'a aucun prix HV
    lowVolume = 3,          -- avertir sous ce nombre d'annonces (0 = jamais)
    undercutPct = 30,       -- avertir si le min est à plus de N % sous la médiane (0 = jamais)
    bagListAll = true,      -- onglet Sacs : tous les objets vendables (sinon seulement désenchantables)
    animations = true,      -- 1.5.1 : animations de la fenêtre
    minimap = { hide = false, angle = 215 },
    ui = {},                -- positions des fenêtres (gérées par UI.lua)
}

local function fillDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            fillDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function initDB()
    local db = _G.HammerAndDustDB
    if type(db) ~= "table" then db = {}; _G.HammerAndDustDB = db end
    db.schema = db.schema or 1
    db.settings = db.settings or {}
    fillDefaults(db.settings, MP.defaults)
    db.names = db.names or {}          -- [itemID] = nom (collecté au scan, pour la recherche)
    db.realms = db.realms or {}        -- [realmKey] = { lastScan, lastCompact, items = { [key] = "packed" } }
    db.deSamples = db.deSamples or {}  -- géré par Disenchant.lua
    MP.db = db
    MP.settings = db.settings
    MP.lang = MP.ResolveLang(db.settings.lang)

    MP.realmKey = MP.RealmKey()
    -- 1.1.2 : reprise des données rangées sous « -Faction » (nom de royaume vide en 1.0/1.1)
    local faction = UnitFactionGroup("player") or "Neutral"
    local oldKey = "-" .. faction
    if oldKey ~= MP.realmKey and db.realms[oldKey] and not db.realms[MP.realmKey] then
        db.realms[MP.realmKey] = db.realms[oldKey]
        db.realms[oldKey] = nil
    end
    local r = db.realms[MP.realmKey]
    if not r then r = { lastScan = 0, lastCompact = 0, items = {} }; db.realms[MP.realmKey] = r end
    r.items = r.items or {}
    MP.realm = r
end

MP:RegisterEvent("PLAYER_LOGIN", function()
    initDB()
    MP:Fire("READY")
end)

------------------------------------------------------------------------
-- Ouverture / fermeture de l'hôtel des ventes → messages AH_OPEN / AH_CLOSED
------------------------------------------------------------------------
MP.ahOpen = false
local function ahOpened()
    if MP.ahOpen then return end
    MP.ahOpen = true
    MP:Fire("AH_OPEN")
end
local function ahClosed()
    if not MP.ahOpen then return end
    MP.ahOpen = false
    MP:Fire("AH_CLOSED")
end
MP:RegisterEvent("AUCTION_HOUSE_SHOW", ahOpened)
MP:RegisterEvent("AUCTION_HOUSE_CLOSED", ahClosed)
MP:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
    if Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.Auctioneer then ahOpened() end
end)
MP:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    if Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.Auctioneer then ahClosed() end
end)

-- bouton du compartiment d'addons (menu de la minicarte)
-- clic gauche = fenêtre, clic droit = options
function HammerAndDust_OnCompartmentClick(_, button)
    if not MP.UI then return end
    if button == "RightButton" and MP.UI.Show then MP.UI:Show("options")
    elseif MP.UI.Toggle then MP.UI:Toggle() end
end
