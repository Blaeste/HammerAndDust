-- Hammer & Dust : valeur de désenchantement + apprentissage par les vrais DE (Codeur 3).
-- API (SPEC) : MP.DE:IsDisenchantable, GetOutcomes, MatPrice, GetValue, Compare.
-- En plus : MP.DE:ItemInfo(item), MP.DE:BracketKey(item), MP.DE:SampleCount(item).
local ADDON, MP = ...

local DE = {}
MP.DE = DE

local floor, max, min = math.floor, math.max, math.min
local MIN_SAMPLES = 20      -- échantillons avant d'utiliser la distribution observée
local CACHE_TTL = 60        -- s : les prix (Auctionator) peuvent changer sans DB_UPDATED

------------------------------------------------------------------------
-- Infos objet (statiques : gardées tant que la session dure)
------------------------------------------------------------------------
local GetItemInfoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local infoCache = {}        -- [id ou lien] = table d'infos
local requested = {}        -- [id] = true : chargement déjà demandé (une seule demande par id)

local function requestLoad(id)
    if not id or requested[id] then return end
    requested[id] = true
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(id)
    end
end

-- Renvoie { id, name, link, quality, ilvl, equipLoc, icon, sellPrice, classID, bindType } ou nil (pas en cache)
function DE:ItemInfo(item)
    if item == nil then return nil end
    local info = infoCache[item]
    if info then return info end
    local id = MP.ItemIDFromLink(item)
    if not id or not GetItemInfoFn then return nil end
    local name, link, quality, ilvl, _, _, _, _, equipLoc, icon, sellPrice, classID, _, bindType = GetItemInfoFn(item)
    if not name then
        requestLoad(id)
        return nil
    end
    info = {
        id = id, name = name, link = link, quality = quality or 0, ilvl = ilvl or 0,
        equipLoc = equipLoc or "", icon = icon, sellPrice = sellPrice or 0,
        classID = classID, bindType = bindType or 0,
    }
    infoCache[item] = info
    return info
end

------------------------------------------------------------------------
-- Désenchantable ?
------------------------------------------------------------------------
local NOT_DE_SLOT = {
    INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true,
    INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true,
}

local function checkInfo(info)
    if info.quality < 2 or info.quality > 4 then return false, "quality" end
    if info.classID ~= 2 and info.classID ~= 4 then return false, "class" end
    if info.equipLoc == "" or NOT_DE_SLOT[info.equipLoc] then return false, "class" end
    if MP.DEData.exclude[info.id] then return false, "excluded" end
    if info.ilvl <= 0 then return false, "ilvl" end
    return true
end

-- -> bool, reason ("loading" | "quality" | "class" | "excluded" | "ilvl" | "noitem")
function DE:IsDisenchantable(item)
    if item == nil then return false, "noitem" end
    local info = self:ItemInfo(item)
    if not info then
        if MP.ItemIDFromLink(item) then return false, "loading" end
        return false, "noitem"
    end
    return checkInfo(info)
end

------------------------------------------------------------------------
-- Ligne de table et clé d'échantillon "q:ilvlMin:classID"
------------------------------------------------------------------------
local function findRow(tbl, ilvl)
    if not tbl or #tbl == 0 then return nil end
    if ilvl < tbl[1][1] then return tbl[1] end
    for i = 1, #tbl do
        local row = tbl[i]
        if ilvl >= row[1] and ilvl <= row[2] then return row end
    end
    return tbl[#tbl]
end

local function rowFor(info)
    local D = MP.DEData
    local tbl = (info.quality == 2 and D.uncommon) or (info.quality == 3 and D.rare) or (info.quality == 4 and D.epic)
    return findRow(tbl, info.ilvl)
end

local function bracketOf(info)
    local row = rowFor(info)
    if not row then return nil end
    return info.quality .. ":" .. row[1] .. ":" .. tostring(info.classID), row
end

function DE:BracketKey(item)
    local info = self:ItemInfo(item)
    if not info or not checkInfo(info) then return nil end
    return (bracketOf(info))
end

local function samplesFor(key)
    local db = MP.db and MP.db.deSamples
    return db and key and db[key]
end

function DE:SampleCount(item)
    local key = self:BracketKey(item)
    local s = samplesFor(key)
    return (s and s.n) or 0, key
end

------------------------------------------------------------------------
-- Caches (prix des matériaux, valeur par tranche) : vidés à DB_UPDATED,
-- à chaque nouvel échantillon, et au plus tard toutes les 60 s.
------------------------------------------------------------------------
local matPriceCache = {}    -- [matID] = prix ou false
local valueCache = {}       -- [bracketKey] = { ev, missing, list, source }
local outcomeCache = {}     -- [bracketKey] = { list, source }
local cacheStamp = 0

local function wipeCaches()
    wipe(matPriceCache)
    wipe(valueCache)
    wipe(outcomeCache)
    cacheStamp = GetTime()
end

local function checkTTL()
    if GetTime() - cacheStamp > CACHE_TTL then wipeCaches() end
end

MP:On("DB_UPDATED", wipeCaches)

------------------------------------------------------------------------
-- Résultats possibles
------------------------------------------------------------------------
local function tableOutcomes(info, row)
    local list = {}
    if info.quality == 2 then
        local pct = (info.classID == 2) and row.weapon or row.armor
        local ess = (info.classID == 2 and row.wess) or row[6]
        if pct[1] > 0 then
            list[#list + 1] = { id = row[3], chance = pct[1] / 100, minQ = row[4], maxQ = row[5], meanQ = (row[4] + row[5]) / 2 }
        end
        if pct[2] > 0 then
            list[#list + 1] = { id = ess, chance = pct[2] / 100, minQ = row[7], maxQ = row[8], meanQ = (row[7] + row[8]) / 2 }
        end
        if pct[3] > 0 and row[9] ~= 0 then
            list[#list + 1] = { id = row[9], chance = pct[3] / 100, minQ = 1, maxQ = 1, meanQ = 1 }
        end
    else
        for i = 1, #row.out do
            local o = row.out[i]
            list[#list + 1] = { id = o[1], chance = o[2], minQ = o[3], maxQ = o[4], meanQ = (o[3] + o[4]) / 2 }
        end
    end
    return list
end

local function byChance(a, b)
    if a.chance ~= b.chance then return a.chance > b.chance end
    return a.id < b.id
end

local function observedOutcomes(sample, tableList)
    local ref = {}
    for i = 1, #tableList do ref[tableList[i].id] = tableList[i] end
    local list = {}
    for matID, m in pairs(sample.m) do
        local hits, total = m[1] or 0, m[2] or 0
        if hits > 0 then
            local mean = total / hits
            local r = ref[matID]
            local rounded = floor(mean + 0.5)
            list[#list + 1] = {
                id = matID, chance = hits / sample.n, meanQ = mean,
                minQ = r and r.minQ or rounded, maxQ = r and r.maxQ or rounded,
            }
        end
    end
    table.sort(list, byChance)
    return list
end

-- -> list, source ("table" | "observed"), nbÉchantillons ; nil si non désenchantable
-- La liste est partagée (cache) : ne pas la modifier.
function DE:GetOutcomes(item)
    local info = self:ItemInfo(item)
    if not info or not checkInfo(info) then return nil end
    local key, row = bracketOf(info)
    if not key then return nil end
    checkTTL()
    local c = outcomeCache[key]
    if c then return c.list, c.source, c.n end
    local list, source = tableOutcomes(info, row), "table"
    local sample = samplesFor(key)
    local n = (sample and sample.n) or 0
    if n >= MIN_SAMPLES and sample.m then
        local obs = observedOutcomes(sample, list)
        if #obs > 0 then list, source = obs, "observed" end
    end
    outcomeCache[key] = { list = list, source = source, n = n }
    return list, source, n
end

------------------------------------------------------------------------
-- Fraîcheur (SPEC 1.1) : "fresh" | "old" | "stale" | "none"
-- MP.Stats:Freshness s'il existe, sinon déduite de l'âge renvoyé par MP.Price.
------------------------------------------------------------------------
local LEVEL_RANK = { fresh = 1, old = 2, stale = 3, none = 4 }
DE.LEVEL_RANK = LEVEL_RANK

local function staleDays()
    local st = MP.settings
    return max(1, tonumber(st and st.staleDays) or 3)
end

-- niveau depuis un âge (jours) et la source du prix
local function levelFromAge(age, source)
    if age == nil then
        if source == "auctionator" then return "old" end
        return source and "old" or "none"
    end
    if age <= 1 then return "fresh" end
    if age <= staleDays() then return "old" end
    return "stale"
end

-- -> prix, niveau, âge (jours|nil), source
local function priceFresh(item)
    if not MP.Price then return nil, "none", nil, nil end
    local p, source, age = MP.Price(item)
    if type(p) ~= "number" or p <= 0 then return nil, "none", nil, nil end
    local level
    if MP.Stats and MP.Stats.Freshness then
        local lv, ag = MP.Stats:Freshness(item)
        if lv and lv ~= "none" then level, age = lv, ag end
    end
    level = level or levelFromAge(age, source)
    return p, level, age, source
end

local function worse(l1, a1, l2, a2)
    if not l1 then return l2, a2 end
    if not l2 then return l1, a1 end
    if LEVEL_RANK[l2] > LEVEL_RANK[l1] then return l2, a2 end
    if LEVEL_RANK[l2] == LEVEL_RANK[l1] and (a2 or 0) > (a1 or 0) then return l2, a2 end
    return l1, a1
end

------------------------------------------------------------------------
-- Prix d'un matériau (règle des essences 3:1)
------------------------------------------------------------------------
-- prix le moins cher des deux, avec la fraîcheur de celui retenu
local function cheapest(p1, l1, a1, p2, l2, a2)
    if p1 and p2 then
        if p2 < p1 then return p2, l2, a2 end
        return p1, l1, a1
    end
    if p1 then return p1, l1, a1 end
    if p2 then return p2, l2, a2 end
    return nil, "none", nil
end

local function matEntry(matID)
    checkTTL()
    local c = matPriceCache[matID]
    if c then return c end
    local D = MP.DEData
    local p, lv, ag = priceFresh(matID)
    local greater, lesser = D.essencePairs[matID], D.essenceLesser[matID]
    if greater then
        -- inférieure = min(P(inf), P(sup)/3)
        local g, gl, ga = priceFresh(greater)
        p, lv, ag = cheapest(p, lv, ag, g and g / 3, gl, ga)
    elseif lesser then
        -- supérieure = min(P(sup), 3*P(inf))
        local l, ll, la = priceFresh(lesser)
        p, lv, ag = cheapest(p, lv, ag, l and l * 3, ll, la)
    end
    c = { p = p, level = p and lv or "none", age = p and ag or nil }
    matPriceCache[matID] = c
    return c
end

-- -> prix unitaire|nil, niveau de fraîcheur, âge
function DE:MatPrice(matID)
    if not matID then return nil, "none", nil end
    local c = matEntry(matID)
    return c.p, c.level, c.age
end

------------------------------------------------------------------------
-- Valeur espérée : somme de chance * meanQ * prix
------------------------------------------------------------------------
-- Un résultat mineur (chance < 15 %) sans prix est ignoré : ev est alors approximatif (approx = true).
-- ev = nil (missing = true) seulement si un résultat majeur n'a pas de prix, ou si aucun n'en a.
local MINOR_CHANCE = 0.15

-- entrée de cache { ev, missing, list, source, n, approx, level, age } ou nil (non désenchantable)
local function valueEntry(item)
    local info = DE:ItemInfo(item)
    if not info or not checkInfo(info) then return nil end
    local key = bracketOf(info)
    if not key then return nil end
    checkTTL()
    local c = valueCache[key]
    if c then return c end
    local list, source, n = DE:GetOutcomes(item)
    if not list then return nil end
    local ev, missing, approx, priced = 0, false, false, false
    local level, age                    -- pire fraîcheur parmi les résultats majeurs
    for i = 1, #list do
        local o = list[i]
        local m = matEntry(o.id)
        if m.p then
            ev = ev + o.chance * o.meanQ * m.p
            priced = true
            if o.chance >= MINOR_CHANCE then level, age = worse(level, age, m.level, m.age) end
        elseif o.chance < MINOR_CHANCE then
            approx = true
        else
            missing = true
        end
    end
    if not priced then missing = true end
    if missing then ev, approx = nil, false end
    c = { ev = ev, missing = missing, list = list, source = source, n = n, approx = approx,
          level = ev and (level or "none") or "none", age = ev and age or nil }
    valueCache[key] = c
    return c
end

-- -> ev|nil, missingPrice, list, source, n, approx, level, age
function DE:GetValue(item)
    local c = valueEntry(item)
    if not c then return nil, false, nil end
    return c.ev, c.missing, c.list, c.source, c.n, c.approx, c.level, c.age
end

------------------------------------------------------------------------
-- Comparaison marchand / HV (net de commission) / DE (SPEC 1.1).
-- bound (facultatif) : objet lié connu de l'appelant ; count : taille de la pile (défaut 1).
------------------------------------------------------------------------
local function isBadLevel(lv) return lv == "stale" or lv == "none" end

-- opts (facultatif) : { noDE = true } -> le désenchantement n'est pas un choix (joueur non enchanteur)
function DE:Compare(item, bound, count, opts)
    local res = { stale = false }
    local info = self:ItemInfo(item)
    if not info then return res end
    count = (type(count) == "number" and count >= 1) and floor(count) or 1
    res.count = count

    if info.sellPrice > 0 then res.vendor = info.sellPrice * count end

    if bound or info.bindType == 1 then
        res.bound = true
    else
        local p, lv, ag = priceFresh(item)
        if p then
            local cut = tonumber(MP.settings and MP.settings.ahCut) or 0.05
            if cut < 0 or cut >= 1 then cut = 0.05 end
            res.ah = p * count
            res.ahNet = floor(res.ah * (1 - cut) + 0.5)
        end
        res.ahLevel, res.ahAge = lv, ag
    end

    -- 1.1.4 : pas de données / peu d'annonces / undercut (prix HV de l'objet lui-même)
    if not res.bound then
        -- 1.1.8 : sans prix marchand (eau/pain de mage invoqués, objets de quête...) l'objet ne se vend
        -- pas à l'HV : pas d'alerte « pas de prix HV »
        res.noData = (res.ahNet == nil) and info.bindType ~= 4 and info.sellPrice > 0
        local s
        if MP.Stats and MP.Stats.Summary then
            if type(item) == "number" then
                s = MP.Stats:Summary(tostring(item))
            elseif MP.DB and MP.DB.KeyFromLink then
                local base, variant = MP.DB:KeyFromLink(item)
                s = (variant and MP.Stats:Summary(variant)) or (base and MP.Stats:Summary(base))
            end
        end
        if s then
            local st = MP.settings or {}
            local low = tonumber(st.lowVolume) or 0
            local lots = tonumber(s.sel) or 0
            if low > 0 and lots > 0 and lots < low then res.lowVolume = lots end
            local pct = tonumber(st.undercutPct) or 0
            if pct > 0 and s.min and s.med and s.med > 0 and s.min < s.med * (1 - pct / 100) then
                res.undercut = floor((1 - s.min / s.med) * 100 + 0.5)
            end
        end
        -- 1.4.9 : prix HV (= le plus bas) à prendre avec prudence -> « ! » dans les listes
        res.unsure = res.ahNet ~= nil and (res.lowVolume or res.undercut or isBadLevel(res.ahLevel)) and true or false
    end

    local c = valueEntry(item)
    if c then
        res.disenchantable = true
        res.deMissing = c.missing
        if c.ev then
            res.de = c.ev * count
            res.approx = c.approx
            res.deLevel, res.deAge = c.level, c.age
        end
    end

    -- meilleur et second choix (HV comparé en net)
    local deCand = res.de
    if opts and opts.noDE then deCand = nil end
    local cands = { { "vendor", res.vendor }, { "ah", res.ahNet }, { "de", deCand } }
    local best, bestV, second, secondV
    for i = 1, 3 do
        local k, v = cands[i][1], cands[i][2]
        if v then
            if not bestV or v > bestV then
                second, secondV = best, bestV
                best, bestV = k, v
            elseif not secondV or v > secondV then
                second, secondV = k, v
            end
        end
    end
    -- écart négligeable avec le marchand (réglage minGain, ex. 10 pa) : vendre au marchand, c'est immédiat
    local minGain = tonumber(MP.settings and MP.settings.minGain) or 0
    if best and best ~= "vendor" and res.vendor and minGain > 0 and bestV - res.vendor < minGain then
        best, bestV, second, secondV = "vendor", res.vendor, nil, nil
        res.smallGap = true
    end
    res.best, res.bestValue, res.second = best, bestV, second
    if bestV and secondV then res.gain = bestV - secondV end
    res.stale = (res.ahNet ~= nil and isBadLevel(res.ahLevel)) or (res.de ~= nil and isBadLevel(res.deLevel)) or false
    return res
end

------------------------------------------------------------------------
-- Affichage partagé (DEPanel, Tooltip) : fraîcheur, icônes des choix, argent sans couleur
------------------------------------------------------------------------
local FRESH_COLOR = { fresh = "40ff40", old = "ffd200", stale = "ff4040", none = "808080" }

-- marque d'un prix HV peu fiable, à mettre devant un montant (la raison est dans l'infobulle)
DE.UNSURE = "|cffff9933!|r "

-- couleur hexadécimale "rrggbb" d'un niveau
function DE:FreshColor(level)
    local t = (MP.Stats and MP.Stats.FRESH_COLOR) or FRESH_COLOR
    return t[level or "none"] or FRESH_COLOR[level or "none"] or "808080"
end

-- couleur en r, g, b (0-1)
function DE:FreshRGB(level)
    local hex = self:FreshColor(level)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

-- texte court traduit (sans couleur), conseil éventuel en 2e retour
function DE:FreshText(level, age)
    if MP.Stats and MP.Stats.FreshText then return MP.Stats:FreshText(level, age) end
    local L = MP.L
    if level == "fresh" then return L["À jour"] end
    if level == "old" then
        if not age then return L["Auctionator"] end
        return string.format(L["Vieux de %d j"], age)
    end
    if level == "stale" then return string.format(L["Périmé : %d j"], age or 0), L["scanne l'HV"] end
    return L["Aucune donnée"]
end

-- icônes et libellés des trois choix (clés françaises, traduites à l'affichage)
DE.CHOICE = {
    vendor = { icon = "Interface\\Icons\\INV_Misc_Coin_01", label = "Marchand", verb = "Vendre au marchand" },
    ah = { icon = "Interface\\Icons\\INV_Misc_Coin_02", label = "HV net", verb = "Vendre à l'HV" },
    de = { icon = "Interface\\Icons\\INV_Enchant_Disenchant", label = "Désench.", verb = "Désenchanter" },
}

-- 12345 -> "1g 23s 45c" sans codes couleur (pour colorer toute une valeur) ; short = comme FormatMoney
-- (1.1.1 : MP.FormatMoney utilise les icônes de pièces sans couleur sur les chiffres : même rendu)
function DE:PlainMoney(copper, short)
    return MP.FormatMoney(copper, short)
end

-- avertissement de fraîcheur d'une comparaison : texte traduit, niveau ("old" | "stale") ou nil si tout est à jour
-- 1.1.4 : tous les avertissements d'une comparaison, du plus grave au moins grave :
-- { {text, level}, ... } (level "stale" = rouge, "old" = jaune) ; liste vide si rien à signaler
function DE:Notices(cmp)
    local out = {}
    if not cmp then return out end
    local L = MP.L
    local st = MP.settings or {}
    if cmp.noData and st.warnNoData then
        out[#out + 1] = { L["! Pas de prix HV : scanne l'HV"], "stale" }
    end
    local warn, wl = self:WarningText(cmp)
    if warn then out[#out + 1] = { warn, wl } end
    if cmp.undercut then
        out[#out + 1] = { string.format(L["! Undercut : min %d %% sous la médiane"], cmp.undercut), "old" }
    end
    if cmp.lowVolume then
        out[#out + 1] = { cmp.lowVolume == 1 and L["! Peu de ventes (1 annonce) : prix peu fiable"]
            or string.format(L["! Peu de ventes (%d annonces) : prix peu fiable"], cmp.lowVolume), "old" }
    end
    return out
end

function DE:WarningText(cmp)
    if not cmp then return nil end
    local L = MP.L
    local wl, wa, what
    if cmp.ahNet and (cmp.ahLevel == "old" or cmp.ahLevel == "stale") then
        wl, wa, what = cmp.ahLevel, cmp.ahAge, L["HV"]
    end
    if cmp.de and (cmp.deLevel == "old" or cmp.deLevel == "stale") then
        if not wl or LEVEL_RANK[cmp.deLevel] > LEVEL_RANK[wl] or (cmp.deLevel == wl and (cmp.deAge or 0) > (wa or 0)) then
            wl, wa, what = cmp.deLevel, cmp.deAge, L["des matériaux"]
        end
    end
    if not wl then return nil end
    if wa then return string.format(L["! Prix %s vieux de %d j : scanne l'HV"], what, wa), wl end
    return string.format(L["! Prix %s d'Auctionator, âge inconnu : scanne l'HV"], what), wl
end

------------------------------------------------------------------------
-- Apprentissage : objet ciblé -> lancement -> réussite -> butin
------------------------------------------------------------------------
local lastUsed      -- { link, t }  dernier objet de sac utilisé
local cast          -- { guid, link }  DE en cours
local lootUntil     -- GetTime() limite pour lire le butin
local lootLink      -- objet désenchanté

local function onUseContainerItem(bag, slot)
    if not (C_Container and C_Container.GetContainerItemLink) then return end
    -- le hook passe après l'appel : le ciblage peut déjà être consommé, on retient donc
    -- tout objet utilisé ; c'est UNIT_SPELLCAST_SENT (sort 13262, < 5 s, nom) qui filtre.
    local link = C_Container.GetContainerItemLink(bag, slot)
    if link then lastUsed = { link = link, t = GetTime(), targeting = SpellIsTargeting and SpellIsTargeting() } end
end

local function hasSalvager()
    local aura = MP.DEData.AURA_SALVAGER
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        return C_UnitAuras.GetPlayerAuraBySpellID(aura) ~= nil
    end
    return false
end

local function onSent(_, unit, target, castGUID, spellID)
    if unit ~= "player" or spellID ~= MP.DEData.SPELL_DISENCHANT then return end
    cast = nil
    if not lastUsed or GetTime() - lastUsed.t > 5 then return end
    local link, targeting = lastUsed.link, lastUsed.targeting
    lastUsed = nil
    -- contrôle prudent : on rejette seulement si le client donne un nom de cible qui n'est
    -- ni l'objet retenu ni le joueur, et que le ciblage n'était pas actif au clic
    if not targeting and type(target) == "string" and target ~= "" and target ~= UnitName("player") then
        local name = link:match("%[(.-)%]")
        if name and name ~= target then return end
    end
    cast = { guid = castGUID, link = link }
end

local function onSucceeded(_, unit, castGUID)
    if unit ~= "player" or not cast or cast.guid ~= castGUID then return end
    lootUntil = GetTime() + 8
    lootLink = cast.link
    cast = nil
end

local function onFailed(_, unit, castGUID)
    if unit ~= "player" or not cast or cast.guid ~= castGUID then return end
    cast = nil
end

local function onLoot()
    if not lootUntil or not lootLink then return end
    local link = lootLink
    if GetTime() > lootUntil or hasSalvager() then lootUntil, lootLink = nil, nil; return end
    if not (GetNumLootItems and GetLootSlotLink and GetLootSlotInfo) then return end
    local n = GetNumLootItems()
    if not n or n == 0 then return end              -- butin pas encore là : on attend LOOT_OPENED
    for i = 1, n do
        -- slot pas encore prêt : on garde la fenêtre pour l'événement suivant (sinon expiration)
        if not GetLootSlotLink(i) then return end
    end
    lootUntil, lootLink = nil, nil                  -- un seul échantillon par DE

    local info = DE:ItemInfo(link)
    if not info or not checkInfo(info) then return end
    local key = bracketOf(info)
    if not key then return end

    local isMat = MP.DEData.isMat
    local got = {}
    local any = false
    for i = 1, n do
        local slotLink = GetLootSlotLink(i)
        local id = MP.ItemIDFromLink(slotLink)
        local _, _, qty = GetLootSlotInfo(i)
        if id and isMat[id] and type(qty) == "number" and qty > 0 then
            got[id] = (got[id] or 0) + qty
            any = true
        end
    end
    if not any then return end

    local db = MP.db and MP.db.deSamples
    if not db then return end
    local s = db[key]
    if type(s) ~= "table" then s = { n = 0, m = {} }; db[key] = s end
    s.m = s.m or {}
    s.n = (s.n or 0) + 1
    for id, qty in pairs(got) do
        local m = s.m[id]
        if not m then m = { 0, 0 }; s.m[id] = m end
        m[1] = m[1] + 1
        m[2] = m[2] + qty
    end
    wipeCaches()
    MP:Fire("DE_SAMPLE", key, s.n)
end

-- sorts du joueur seulement : petit frame à nous avec RegisterUnitEvent (pas les sorts de tout le raid)
local castFrame = CreateFrame("Frame")
local castHandlers = {
    UNIT_SPELLCAST_SENT = onSent,
    UNIT_SPELLCAST_SUCCEEDED = onSucceeded,
    UNIT_SPELLCAST_FAILED = onFailed,
    UNIT_SPELLCAST_INTERRUPTED = onFailed,
}
castFrame:SetScript("OnEvent", function(_, event, ...)
    local fn = castHandlers[event]
    if fn then MP.SafeCall(fn, event, ...) end
end)

MP:On("READY", function()
    if C_Container and C_Container.UseContainerItem then
        hooksecurefunc(C_Container, "UseContainerItem", onUseContainerItem)
    end
    for event in pairs(castHandlers) do
        if castFrame.RegisterUnitEvent then
            castFrame:RegisterUnitEvent(event, "player")
        else
            castFrame:RegisterEvent(event)  -- les gestionnaires filtrent déjà unit == "player"
        end
    end
    MP:RegisterEvent("LOOT_READY", onLoot)
    MP:RegisterEvent("LOOT_OPENED", onLoot)
end)
