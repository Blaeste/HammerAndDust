-- Hammer & Dust : base de l'historique des prix (format compact « packed », voir SPEC.md §Données).
-- Codeur 1 (moteur). Un objet = une chaîne "day,min,med,avg,qty,sel;day,..." par clé et par royaume.
local ADDON, MP = ...

local DB = {}
MP.DB = DB

local floor, max, min = math.floor, math.max, math.min
local tonumber, tostring, type, pairs = tonumber, tostring, type, pairs
local strfind, strmatch, strlower, strsub, strchar = string.find, string.match, string.lower, string.sub, string.char
local gmatch, gsub, format = string.gmatch, string.gsub, string.format
local tconcat, tsort = table.concat, table.sort

------------------------------------------------------------------------
-- Caches (vidés à DB_UPDATED). Historiques en table à valeurs faibles.
------------------------------------------------------------------------
local weakMeta = { __mode = "v" }
local histCache = setmetatable({}, weakMeta)
local latestCache = setmetatable({}, weakMeta)
local lowerNames = {}     -- [itemID] = nom en minuscules | false
local countCache = nil
local recentCache = nil   -- résultat de Search("") complet (trié)

local function clearCaches()
    histCache = setmetatable({}, weakMeta)
    latestCache = setmetatable({}, weakMeta)
    lowerNames = {}
    countCache = nil
    recentCache = nil
end
MP:On("DB_UPDATED", clearCaches)

-- table des objets du royaume courant (nil avant READY)
local function items()
    local r = MP.realm
    return r and r.items
end

-- arrondi entier (prix, quantités)
local function int(x)
    x = tonumber(x) or 0
    if x >= 0 then return floor(x + 0.5) end
    return -floor(-x + 0.5)
end

------------------------------------------------------------------------
-- Enregistrements : "day,min,med,avg,qty,sel"
------------------------------------------------------------------------
local REC_PAT = "^(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+),(%-?%d+)$"

local function parseRec(s)
    if not s then return nil end
    local d, mn, md, av, q, se = strmatch(s, REC_PAT)
    if not d then return nil end
    return {
        day = tonumber(d), min = tonumber(mn), med = tonumber(md),
        avg = tonumber(av), qty = tonumber(q), sel = tonumber(se),
    }
end

-- 1.4.11 : jamais %d pour un prix. Le jeu le limite à 32 bits (2 147 483 647 cuivres = 214 748 po) et
-- lève une erreur au-dessus ; %.0f écrit le même texte, sans cette limite.
local function packRec(r)
    return format("%.0f,%.0f,%.0f,%.0f,%.0f,%.0f", int(r.day), int(r.min), int(r.med), int(r.avg), int(r.qty), int(r.sel))
end

local function byDay(a, b) return a.day < b.day end

local function parseAll(packed)
    local list = {}
    local sorted = true
    for s in gmatch(packed, "[^;]+") do
        local r = parseRec(s)
        if r then
            local n = #list
            if n > 0 and list[n].day > r.day then sorted = false end
            list[n + 1] = r
        end
    end
    if not sorted then tsort(list, byDay) end
    return list
end

local function packAll(list)
    local parts = {}
    for i = 1, #list do parts[i] = packRec(list[i]) end
    return tconcat(parts, ";")
end

-- même jour : le dernier scan remplace (1.4.8 : le plus bas aussi, celui du matin peut être déjà vendu)
local function mergeSameDay(old, new)
    local m = {
        day = int(new.day), min = new.min, med = new.med,
        avg = new.avg, qty = new.qty, sel = new.sel,
    }
    local om, nm = tonumber(old.min), tonumber(new.min)
    if om and om > 0 and (not nm or nm <= 0) then m.min = om end
    return m
end

-- exposés pour Stats.lua / outils (lecture seule)
DB._parseAll = parseAll
DB._packAll = packAll

------------------------------------------------------------------------
-- Clés : "itemID" et variante "itemID:sSUFFIX" ou "itemID:b1234.567"
------------------------------------------------------------------------
function DB:KeyFromLink(link)
    if type(link) == "number" then return tostring(floor(link)), nil end
    if type(link) ~= "string" then return nil end
    local istr = strmatch(link, "item:([^|]+)")
    if not istr then
        local id = tonumber(link)
        if id then return tostring(floor(id)), nil end
        return nil
    end
    -- champs : 1 itemID, 2 enchant, 3-6 gemmes, 7 suffixe, 8 unique, 9 niveau, 10 spé,
    --          11 masque, 12 contexte, 13 nb bonus, 14.. bonusIDs
    local f, n = {}, 0
    for v in gmatch(istr .. ":", "([^:]*):") do
        n = n + 1
        f[n] = v
    end
    local id = tonumber(f[1])
    if not id then return nil end
    local base = tostring(id)
    local suffix = tonumber(f[7])
    if suffix and suffix ~= 0 then
        return base, base .. ":s" .. suffix
    end
    local nb = tonumber(f[13])
    if nb and nb > 0 then
        local b = {}
        for i = 1, nb do
            local v = tonumber(f[13 + i])
            if v then b[#b + 1] = v end
        end
        if #b > 0 then return base, base .. ":b" .. tconcat(b, ".") end
    end
    return base, nil
end

------------------------------------------------------------------------
-- Lecture
------------------------------------------------------------------------
-- tableau trié { {day,min,med,avg,qty,sel}, ... } ; NE PAS modifier (partagé via le cache)
function DB:GetHistory(key)
    if key == nil then return nil end
    key = tostring(key)
    local h = histCache[key]
    if h then return h end
    local it = items()
    if not it then return nil end
    local packed = it[key]
    if type(packed) ~= "string" or packed == "" then return nil end
    h = parseAll(packed)
    if #h == 0 then return nil end
    histCache[key] = h
    return h
end

-- dernier enregistrement seulement (sans parser tout l'historique)
function DB:GetLatest(key)
    if key == nil then return nil end
    key = tostring(key)
    local r = latestCache[key]
    if r then return r end
    local h = histCache[key]
    if h then
        r = h[#h]
        latestCache[key] = r
        return r
    end
    local it = items()
    if not it then return nil end
    local packed = it[key]
    if type(packed) ~= "string" or packed == "" then return nil end
    local pos = strmatch(packed, ".*();")   -- position du dernier « ; »
    r = parseRec(pos and strsub(packed, pos + 1) or packed)
    if r then latestCache[key] = r end
    return r
end

------------------------------------------------------------------------
-- Écriture (scan) : ajout en fin, fusion si même jour, insertion triée sinon
------------------------------------------------------------------------
function DB:Write(key, rec)
    local it = items()
    if not it or key == nil or type(rec) ~= "table" or not rec.day then return end
    key = tostring(key)
    local day = int(rec.day)
    local packed = it[key]
    if type(packed) ~= "string" or packed == "" then
        it[key] = packRec(rec)
    else
        local pos = strmatch(packed, ".*();")
        local last = parseRec(pos and strsub(packed, pos + 1) or packed)
        if not last then
            -- chaîne abîmée : on repart de zéro pour cette clé
            it[key] = packRec(rec)
        elseif last.day == day then
            local line = packRec(mergeSameDay(last, rec))
            if pos then
                it[key] = strsub(packed, 1, pos - 1) .. ";" .. line
            else
                it[key] = line
            end
        elseif last.day < day then
            it[key] = packed .. ";" .. packRec(rec)
        else
            -- jour antérieur au dernier (rare) : insertion triée
            local list = parseAll(packed)
            local done = false
            for i = 1, #list do
                if list[i].day == day then
                    list[i] = mergeSameDay(list[i], rec)
                    done = true
                    break
                end
            end
            if not done then
                list[#list + 1] = {
                    day = day, min = rec.min, med = rec.med,
                    avg = rec.avg, qty = rec.qty, sel = rec.sel,
                }
                tsort(list, byDay)
            end
            it[key] = packAll(list)
        end
    end
    histCache[key] = nil
    latestCache[key] = nil
end

------------------------------------------------------------------------
-- Recherche par nom (insensible à la casse, accents latins compris)
------------------------------------------------------------------------
-- minuscules UTF-8 pour À..Þ (sauf ×) et OE (oe)
local function lowerUTF8(s)
    s = strlower(s)
    s = gsub(s, "\195([\128-\158])", function(c)
        local b = c:byte()
        if b == 151 then return nil end   -- « × » : inchangé
        return "\195" .. strchar(b + 32)
    end)
    s = gsub(s, "\197\146", "\197\147")
    return s
end

local function isBaseKey(key)
    return type(key) == "string" and not strfind(key, ":", 1, true)
end

function DB:Search(text, maxCount)
    maxCount = floor(tonumber(maxCount) or 50)
    if maxCount < 1 then maxCount = 50 end
    local res = {}
    local it = items()
    if not it then return res end
    local names = (MP.db and MP.db.names) or {}
    text = strmatch(tostring(text or ""), "^%s*(.-)%s*$") or ""

    if text == "" then
        -- objets les plus récemment vus (puis les plus abondants)
        if not recentCache then
            local cand = {}
            for key in pairs(it) do
                if isBaseKey(key) then
                    local id = tonumber(key)
                    local r = id and DB:GetLatest(key)
                    if r then cand[#cand + 1] = { id = id, day = r.day, qty = r.qty or 0 } end
                end
            end
            tsort(cand, function(a, b)
                if a.day ~= b.day then return a.day > b.day end
                if a.qty ~= b.qty then return a.qty > b.qty end
                return a.id < b.id
            end)
            recentCache = {}
            for i = 1, #cand do recentCache[i] = cand[i].id end
        end
        for i = 1, min(maxCount, #recentCache) do res[i] = recentCache[i] end
        return res
    end

    local needle = lowerUTF8(text)
    local numeric = tonumber(text)
    local cand = {}
    for key in pairs(it) do
        if isBaseKey(key) then
            local id = tonumber(key)
            if id then
                local ln = lowerNames[id]
                if ln == nil then
                    local nm = names[id]
                    ln = (type(nm) == "string" and lowerUTF8(nm)) or false
                    lowerNames[id] = ln
                end
                if (ln and strfind(ln, needle, 1, true)) or (numeric and id == numeric) then
                    cand[#cand + 1] = id
                end
            end
        end
    end
    tsort(cand, function(a, b)
        local na, nb = lowerNames[a] or "", lowerNames[b] or ""
        if na ~= nb then return na < nb end
        return a < b
    end)
    for i = 1, min(maxCount, #cand) do res[i] = cand[i] end
    return res
end

-- nombre de clés de base (objets) du royaume
function DB:Count()
    if countCache then return countCache end
    local it = items()
    if not it then return 0 end
    local n = 0
    for key in pairs(it) do
        if isBaseKey(key) then n = n + 1 end
    end
    countCache = n
    return n
end

------------------------------------------------------------------------
-- Compaction quotidienne (tâche découpée "compact")
--  > keepDaily jours : regroupé par tranche de 7 jours (day = 1er jour de la tranche)
--  > keepDays jours  : supprimé ; objet sans enregistrement : supprimé
-- Une tranche n'est regroupée que lorsqu'elle est ENTIÈREMENT ancienne :
-- elle n'est donc regroupée qu'une fois (pas de moyenne de moyennes).
------------------------------------------------------------------------
local function aggregate(bucket, bs)
    local n = #bucket
    if n == 1 and bucket[1].day == bs then return bucket[1] end
    local mn, sMed, sAvg, sAvgQ, sQ, sSel = nil, 0, 0, 0, 0, 0
    for i = 1, n do
        local r = bucket[i]
        if not mn or r.min < mn then mn = r.min end
        sMed = sMed + r.med
        sAvg = sAvg + r.avg
        sAvgQ = sAvgQ + r.avg * r.qty
        sQ = sQ + r.qty
        sSel = sSel + r.sel
    end
    return {
        day = bs, min = mn, med = sMed / n,
        avg = (sQ > 0) and (sAvgQ / sQ) or (sAvg / n),
        qty = sQ / n, sel = sSel / n,
    }
end

local function compactList(list, cutDel, cutDaily)
    local out = {}
    local bucket, bStart = nil, nil
    for i = 1, #list do
        local r = list[i]
        if r.day >= cutDel then
            local bs = r.day - (r.day % 7)
            if bs + 6 < cutDaily then
                if bStart ~= bs then
                    if bucket then out[#out + 1] = aggregate(bucket, bStart) end
                    bucket, bStart = {}, bs
                end
                bucket[#bucket + 1] = r
            else
                if bucket then out[#out + 1] = aggregate(bucket, bStart) end
                bucket, bStart = nil, nil
                out[#out + 1] = r
            end
        end
    end
    if bucket then out[#out + 1] = aggregate(bucket, bStart) end
    return out
end

-- Faut-il compacter cette clé ? Sans créer de table :
--  - 1er enregistrement à supprimer -> oui ;
--  - sinon on regarde le plus vieil enregistrement QUOTIDIEN (tranche pas encore ancienne
--    à la compaction précédente) : oui si sa tranche est maintenant entièrement ancienne.
local function needsCompact(packed, cutDel, cutDaily, prevCutDaily)
    local fd = tonumber(strmatch(packed, "^(%-?%d+),"))
    if not fd or fd < cutDel then return true end
    if not prevCutDaily then return (fd - (fd % 7)) + 6 < cutDaily end
    for ds in gmatch(packed, "(%-?%d+),[^;]*") do
        local d = tonumber(ds)
        local bs = d - (d % 7)
        if bs + 6 >= prevCutDaily then
            return bs + 6 < cutDaily
        end
    end
    return false
end

function DB:Compact()
    local realm = MP.realm
    if not realm or type(realm.items) ~= "table" then return false end
    if MP.testMode then return false end   -- jamais sur le royaume de test
    if MP:IsJobRunning("compact") then return false end
    return MP:RunJob("compact", function()
        local it = realm.items
        -- liste des clés d'abord (sans céder la main : la table peut grossir pendant un scan)
        local keys, n = {}, 0
        for key in pairs(it) do
            n = n + 1
            keys[n] = key
        end
        local s = MP.settings or MP.defaults
        local keepDaily = max(1, floor(tonumber(s.keepDaily) or 14))
        local keepDays = max(keepDaily + 7, floor(tonumber(s.keepDays) or 90))
        local today = MP.Today()
        local cutDaily = today - keepDaily
        local cutDel = today - keepDays
        -- limite « quotidien » lors de la compaction précédente (nil = inconnue -> test complet)
        local lc = tonumber(realm.lastCompact) or 0
        local prevCutDaily = (lc > 0) and (lc - keepDaily) or nil
        local changed = 0
        for i = 1, n do
            local key = keys[i]
            local packed = it[key]
            if type(packed) ~= "string" or packed == "" then
                if packed ~= nil then
                    it[key] = nil
                    changed = changed + 1
                end
            else
                if needsCompact(packed, cutDel, cutDaily, prevCutDaily) then
                    local out = compactList(parseAll(packed), cutDel, cutDaily)
                    if #out == 0 then
                        it[key] = nil
                        changed = changed + 1
                    else
                        local np = packAll(out)
                        if np ~= packed then
                            it[key] = np
                            changed = changed + 1
                        end
                    end
                end
            end
            if i % 20 == 0 then MP.Yield() end
        end
        realm.lastCompact = today
        return changed
    end, function(ok, changed)
        if ok and type(changed) == "number" and changed > 0 then MP:Fire("DB_UPDATED") end
    end)
end

-- compaction si pas encore faite aujourd'hui
function DB:CompactIfNeeded()
    local r = MP.realm
    if MP.testMode then return false end
    if r and (tonumber(r.lastCompact) or 0) < MP.Today() then return DB:Compact() end
    return false
end

MP:On("READY", function()
    -- royaume de test resté dans la SV (session /hd test précédente) : supprimé
    local realms = MP.db and MP.db.realms
    if type(realms) == "table" then
        local stale = {}
        for key in pairs(realms) do
            if type(key) == "string" and strsub(key, -5) == "-Test" then stale[#stale + 1] = key end
        end
        for i = 1, #stale do realms[stale[i]] = nil end
    end
    -- laisser passer la connexion avant le travail de fond
    if C_Timer and C_Timer.After then
        C_Timer.After(10, function() DB:CompactIfNeeded() end)
    else
        DB:CompactIfNeeded()
    end
end)

------------------------------------------------------------------------
-- Données de test (/hd test) : 10 objets, 45 jours, tendances visibles
------------------------------------------------------------------------
local TEST_DAYS = 45
-- base = médiane de départ (cuivre), qty = quantité typique, shape = forme de la tendance
local TEST_ITEMS = {
    { id = 10940, name = "Poussière étrange",            base = 1500,   qty = 300,  shape = "up" },
    { id = 11083, name = "Poussière d'âme",              base = 3500,   qty = 180,  shape = "flat" },
    { id = 11137, name = "Poussière de vision",          base = 6000,   qty = 140,  shape = "down" },
    { id = 11176, name = "Poussière de rêve",            base = 12000,  qty = 220,  shape = "rally" },
    { id = 16204, name = "Poussière d'illusion",         base = 25000,  qty = 260,  shape = "dip" },
    { id = 16203, name = "Essence éternelle supérieure", base = 110000, qty = 40,   shape = "crash" },
    { id = 14344, name = "Grand éclat brillant",         base = 150000, qty = 35,   shape = "spike" },
    { id = 20725, name = "Cristal de nexus",             base = 450000, qty = 12,   shape = "down" },
    { id = 2589,  name = "Étoffe de lin",                base = 30,     qty = 800,  shape = "flat" },
    { id = 14047, name = "Étoffe runique",               base = 6500,   qty = 1200, shape = "up" },
}

local function shapeFactor(shape, t)   -- t : 0 (il y a 44 j) -> 1 (aujourd'hui)
    if shape == "up" then return 0.85 + 0.40 * t end
    if shape == "down" then return 1.25 - 0.40 * t end
    if shape == "rally" then return (t < 0.85) and 1 or 1.28 end
    if shape == "crash" then return (t < 0.85) and 1.05 or 0.72 end
    if shape == "dip" then return 1 - 0.30 * math.exp(-((t - 0.5) / 0.12) ^ 2) end
    if shape == "spike" then return 1 + 0.60 * math.exp(-((t - 0.75) / 0.05) ^ 2) end
    return 1
end

local function clientItemName(id)
    local nm
    if C_Item and C_Item.GetItemNameByID then nm = C_Item.GetItemNameByID(id) end
    if not nm and C_Item and C_Item.GetItemInfo then nm = C_Item.GetItemInfo(id) end
    if not nm and GetItemInfo then nm = GetItemInfo(id) end
    if not nm and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return nm
end

-- Les données factices vont dans un royaume à part « <royaume>-Test » (recréé à chaque appel),
-- actif jusqu'au /reload : les vraies données ne sont jamais touchées.
function DB:InjectTestData()
    if not MP.db or not MP.realmKey then return 0 end
    MP:CancelJob("compact")
    if MP.Scan and MP.Scan.IsRunning and MP.Scan:IsRunning() then MP.Scan:Cancel(true) end
    MP.testMode = true
    local testRealm = { lastScan = 0, lastCompact = MP.Today(), items = {} }
    MP.db.realms[MP.realmKey .. "-Test"] = testRealm
    MP.realm = testRealm
    local it = testRealm.items
    local names = MP.db.names
    local today = MP.Today()
    for k = 1, #TEST_ITEMS do
        local def = TEST_ITEMS[k]
        -- générateur pseudo-aléatoire déterministe (Park-Miller) : même jeu à chaque fois
        local seed = 12345 + def.id
        local function rnd()
            seed = (seed * 16807) % 2147483647
            return seed / 2147483647
        end
        local list = {}
        for i = 0, TEST_DAYS - 1 do
            local day = today - (TEST_DAYS - 1) + i
            local t = i / (TEST_DAYS - 1)
            local gap = rnd() < 0.12 and i < TEST_DAYS - 2   -- quelques jours sans scan
            local noise = 1 + 0.08 * (rnd() - 0.5)
            local dow = day % 7                               -- 0 = jeudi
            local weekend = (dow == 2 or dow == 3) and 1.04 or 1
            local med = def.base * shapeFactor(def.shape, t) * noise * weekend
            local mn = med * (0.82 + 0.10 * rnd())
            local avg = med * (1.03 + 0.08 * rnd())
            local qty = def.qty * (0.6 + 0.8 * rnd())
            local sel = qty / max(1, def.qty / 9) + rnd() * 3
            if not gap then
                list[#list + 1] = {
                    day = day, min = max(1, mn), med = max(1, med), avg = max(1, avg),
                    qty = max(1, qty), sel = max(1, sel),
                }
            end
        end
        it[tostring(def.id)] = packAll(list)
        local nm = clientItemName(def.id)
        if nm then
            names[def.id] = nm
        elseif not names[def.id] then
            names[def.id] = MP.L[def.name]
        end
    end
    clearCaches()
    MP:Print(MP.L["Mode test : données factices jusqu'au /reload."])
    MP:Fire("DB_UPDATED")
    return #TEST_ITEMS
end

------------------------------------------------------------------------
-- Effacer le royaume courant
------------------------------------------------------------------------
function DB:Reset()
    local r = MP.realm
    if not r then return end
    MP:CancelJob("compact")
    if MP.Scan and MP.Scan.IsRunning and MP.Scan:IsRunning() then MP.Scan:Cancel(true) end
    r.items = {}
    r.lastCompact = 0   -- lastScan gardé : le serveur garde son propre délai
    clearCaches()
    MP:Fire("DB_UPDATED")
end
