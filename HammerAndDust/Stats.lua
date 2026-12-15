-- Hammer & Dust : statistiques sur l'historique (résumé, séries pour le graphe) et MP.Price.
-- Codeur 1 (moteur).
local ADDON, MP = ...

local Stats = {}
MP.Stats = Stats

local floor, max, abs = math.floor, math.max, math.abs
local tonumber, tostring, type = tonumber, tostring, type

------------------------------------------------------------------------
-- Cache des résumés : vidé à DB_UPDATED et au changement de jour (âge)
------------------------------------------------------------------------
local cache = {}      -- [key] = résumé | false (pas de données)
local cacheDay = nil

MP:On("DB_UPDATED", function() cache = {} end)

local function checkDay()
    local today = MP.Today()
    if today ~= cacheDay then
        cache = {}
        cacheDay = today
    end
    return today
end

local function settingsMA()
    local s = MP.settings or MP.defaults
    local nS = max(1, floor(tonumber(s.maShort) or 3))
    local nL = max(nS, floor(tonumber(s.maLong) or 14))
    return nS, nL
end

-- moyenne des med des n derniers enregistrements jusqu'à l'index last (inclus)
local function avgLastMed(hist, last, n)
    local s, c = 0, 0
    local first = max(1, last - n + 1)
    for i = last, first, -1 do
        s = s + hist[i].med
        c = c + 1
    end
    if c == 0 then return nil end
    return s / c
end

-- % entre le dernier med et le med de l'enregistrement le plus proche de (day - N)
-- L'enregistrement de référence doit être au moins ~N jours plus vieux (tolérance N/4).
local function change(hist, N)
    local n = #hist
    if n < 2 then return nil end
    local last = hist[n]
    local target = last.day - N
    local limit = target + max(1, floor(N / 4))
    local best, bestDist
    for i = n - 1, 1, -1 do
        local r = hist[i]
        if r.day <= limit and r.day < last.day then
            local d = abs(r.day - target)
            if not bestDist or d < bestDist then
                best, bestDist = r, d
            end
            if r.day <= target then break end   -- plus loin = plus éloigné de la cible
        end
    end
    if not best or not best.med or best.med <= 0 then return nil end
    return (last.med - best.med) / best.med * 100
end

------------------------------------------------------------------------
-- Résumé d'une clé
------------------------------------------------------------------------
function Stats:Summary(key)
    if key == nil then return nil end
    key = tostring(key)
    local today = checkDay()
    local c = cache[key]
    if c ~= nil then return c or nil end
    local hist = MP.DB:GetHistory(key)
    if not hist or #hist == 0 then
        cache[key] = false
        return nil
    end
    local nS, nL = settingsMA()
    local n = #hist
    local last = hist[n]
    local maS = avgLastMed(hist, n, nS)
    local maL = avgLastMed(hist, n, nL)
    local trend = "flat"
    if maS and maL and maL > 0 then
        if maS > maL * 1.03 then
            trend = "up"
        elseif maS < maL * 0.97 then
            trend = "down"
        end
    end
    local res = {
        day = last.day, min = last.min, med = last.med, avg = last.avg, qty = last.qty, sel = last.sel,
        maShort = maS, maLong = maL, trend = trend,
        chg1 = change(hist, 1), chg7 = change(hist, 7), chg30 = change(hist, 30),
        age = max(0, today - last.day),
    }
    cache[key] = res
    return res
end

------------------------------------------------------------------------
-- Séries alignées sur les `days` derniers jours (trous = nil) ; out.n = days
------------------------------------------------------------------------
function Stats:Series(key, days)
    days = floor(tonumber(days) or 30)
    if days < 1 then days = 30 end
    local today = MP.Today()
    local first = today - days + 1
    local out = { n = days, days = {}, min = {}, med = {}, avg = {}, qty = {}, sel = {}, maLong = {} }
    for i = 1, days do out.days[i] = first + i - 1 end
    if key == nil then return out end
    local hist = MP.DB:GetHistory(tostring(key))
    if not hist then return out end
    local h = #hist
    for j = 1, h do
        local r = hist[j]
        local i = r.day - first + 1
        if i >= 1 and i <= days then
            out.min[i] = r.min
            out.med[i] = r.med
            out.avg[i] = r.avg
            out.qty[i] = r.qty
            out.sel[i] = r.sel
        end
    end
    -- MA longue continue du 1er au dernier jour avec données (y compris les jours sans scan)
    local _, nL = settingsMA()
    local lastDay = hist[h].day
    local j = 0   -- index du dernier enregistrement <= jour courant
    for i = 1, days do
        local d = first + i - 1
        while j < h and hist[j + 1].day <= d do j = j + 1 end
        if j >= 1 and d <= lastDay then
            out.maLong[i] = avgLastMed(hist, j, nL)
        end
    end
    return out
end

------------------------------------------------------------------------
-- Résolution : objet, lien ou clé ("123", "123:s45", "123:b1.2") -> base, variante|nil
------------------------------------------------------------------------
local function resolveKeys(x)
    if x == nil then return nil end
    if type(x) == "number" then return tostring(floor(x)), nil end
    if type(x) ~= "string" then return nil end
    local b = string.match(x, "^(%d+):[sb]")
    if b then return b, x end   -- déjà une clé de variante
    return MP.DB:KeyFromLink(x)
end

local function staleDays()
    local s = MP.settings or MP.defaults
    return max(1, tonumber(s.staleDays) or 3)
end

-- prix Auctionator s'il est chargé (testé par existence)
local function auctionatorPrice(base)
    local id = tonumber(base)
    local A = _G.Auctionator
    if id and type(A) == "table" and A.Database and type(A.API) == "table" and type(A.API.v1) == "table"
        and A.API.v1.GetAuctionPriceByItemID then
        local p = A.API.v1.GetAuctionPriceByItemID(ADDON, id)
        if type(p) == "number" and p > 0 then return p end
    end
    return nil
end

------------------------------------------------------------------------
-- MP.Price(itemOrLink) -> copper, source ("scan" | "avg" | "auctionator"), ageDays|nil
------------------------------------------------------------------------
-- 1.4.9 : toujours le plus bas connu, même ancien (l'âge est renvoyé : l'appelant avertit).
-- À revoir vers la médiane quand le marché sera stable et les données nombreuses.
function MP.Price(itemOrLink)
    local base, variant = resolveKeys(itemOrLink)
    if not base then return nil end
    -- variante à suffixe d'abord, puis la clé de base
    for pass = 1, 2 do
        local key = (pass == 1) and variant or base
        if key then
            local s = Stats:Summary(key)
            if s then
                if s.min and s.min > 0 then return s.min, "scan", s.age end
                if s.maLong and s.maLong > 0 then return floor(s.maLong + 0.5), "avg", s.age end
            end
        end
    end
    local p = auctionatorPrice(base)
    if p then return p, "auctionator", nil end
    return nil
end

------------------------------------------------------------------------
-- Fraîcheur (SPEC 1.1) : "fresh" | "old" | "stale" | "none"
------------------------------------------------------------------------
Stats.FRESH_COLOR = { fresh = "40ff40", old = "ffd200", stale = "ff4040", none = "808080" }

local function levelOf(age)
    if age <= 1 then return "fresh" end
    if age <= staleDays() then return "old" end
    return "stale"
end

-- -> level, ageDays|nil (variante d'abord, comme MP.Price)
function Stats:Freshness(itemOrLinkOrKey)
    local base, variant = resolveKeys(itemOrLinkOrKey)
    if not base then return "none", nil end
    local best
    for pass = 1, 2 do
        local key = (pass == 1) and variant or base
        if key then
            local s = self:Summary(key)
            if s and (not best or s.age < best) then best = s.age end
        end
        if best and pass == 1 then break end   -- la variante a des données : on s'y tient
    end
    if best then return levelOf(best), best end
    if auctionatorPrice(base) then return "old", nil end   -- âge inconnu
    return "none", nil
end

-- texte court traduit, sans couleur ; 2e retour pour "stale" : le conseil « scanne l'HV »
function Stats:FreshText(level, age)
    local L = MP.L
    if level == "fresh" then return L["À jour"] end
    if level == "old" then
        if not age then return L["Auctionator"] end
        return string.format(L["Vieux de %d j"], age)
    end
    if level == "stale" then
        return string.format(L["Périmé : %d j"], age or 0), L["scanne l'HV"]
    end
    return L["Aucune donnée"]
end
