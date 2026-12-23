-- Hammer & Dust : lignes de prix et de désenchantement dans les infobulles d'objet (Codeur 3).
-- Accroche double : TooltipDataProcessor (si présent) + hooksecurefunc des setters de GameTooltip
-- (certaines infobulles Forever contournent le processor). Un drapeau par infobulle, remis à zéro
-- par OnTooltipCleared, évite les doublons. :Show() seulement depuis une accroche de setter qui a ajouté des lignes.
local ADDON, MP = ...
local L = MP.L

local max = math.max
local done = setmetatable({}, { __mode = "k" })     -- [tooltip] = true : lignes déjà ajoutées
local hooked = setmetatable({}, { __mode = "k" })   -- [tooltip] = true : OnTooltipCleared accroché
local summaryCache = {}                             -- [clé] = résumé ou false

local LABEL = "|cff33ccffHammer & Dust|r"
local DIM = "|cff9a9a9e"
local ARROW_UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:-2|t"
local ARROW_DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:2|t"

-- infobulles de comparaison : pas de prix (trop chargé)
local SKIP = {}

local cacheDay = 0                                  -- jour des résumés en cache (l'âge change à minuit)

MP:On("DB_UPDATED", function() wipe(summaryCache) end)

------------------------------------------------------------------------
-- Résumé de prix (variante à suffixe d'abord, puis l'objet de base)
------------------------------------------------------------------------
local function cachedSummary(key)
    if not key then return nil end
    local today = MP.Today()
    if today ~= cacheDay then wipe(summaryCache); cacheDay = today end
    local s = summaryCache[key]
    if s == nil then
        s = (MP.Stats and MP.Stats.Summary and MP.Stats:Summary(key)) or false
        summaryCache[key] = s
    end
    return s or nil
end

local function summaryFor(link)
    if not (MP.DB and MP.DB.KeyFromLink) then return nil end
    local base, variant = MP.DB:KeyFromLink(link)
    return cachedSummary(variant) or cachedSummary(base)
end

------------------------------------------------------------------------
-- Construction des lignes
------------------------------------------------------------------------
-- ligne « x20 : total » (pile)
local function addCount(tt, unit, count)
    if not MP.settings.tipStack then return false end
    if not unit or type(count) ~= "number" or count <= 1 then return false end
    tt:AddLine(DIM .. "   x" .. count .. " : |r" .. MP.FormatMoney(unit * count, true), 1, 1, 1, false)
    return true
end

-- fraîcheur du prix de l'objet -> texte coloré
local function freshTag(link, age)
    local DE = MP.DE
    if not DE then return "" end
    local level
    if MP.Stats and MP.Stats.Freshness then level, age = MP.Stats:Freshness(link) end
    if not level or level == "none" then
        if not age then return "" end
        local sd = tonumber(MP.settings and MP.settings.staleDays) or 3
        level = (age <= 1 and "fresh") or (age <= sd and "old") or "stale"
    end
    return "|cff" .. DE:FreshColor(level) .. DE:FreshText(level, age) .. "|r"
end

-- -> prix unitaire (min) ou nil, ligne « xN » ajoutée ?
local function priceLine(tt, link, count)
    local s = summaryFor(link)
    if not s then return nil, false end
    local st = MP.settings
    -- 1.1.2 : lignes courtes (l'infobulle ne doit pas s'élargir)
    -- ligne 1 : Hammer & Dust : <min>  (<médiane>)
    local line1 = LABEL .. " : " .. MP.FormatMoney(s.min, true)
    if st.tipMedian and s.med and s.med ~= s.min then
        line1 = line1 .. "  " .. DIM .. "(" .. MP.FormatMoney(s.med, true) .. DIM .. ")|r"
    end
    tt:AddLine(line1, 1, 1, 1, false)
    -- ligne 2 : 3.8k en vente, 52 annonces  ^+5.2 % 7 j  À jour
    local parts = {}
    -- 1.1.10 : « 0 annonce » = donnée d'un scan d'avant 1.1.2 (champ non compté) : on n'affiche que la quantité
    if not st.tipQty then
        -- case décochée
    elseif (s.sel or 0) > 0 then
        parts[#parts + 1] = DIM .. string.format(L["%s en vente, %s annonces"],
            MP.FormatCount(s.qty or 0), MP.FormatCount(s.sel)) .. "|r"
    else
        parts[#parts + 1] = DIM .. string.format(L["%s en vente"], MP.FormatCount(s.qty or 0)) .. "|r"
    end
    local chg = st.tipTrend and s.chg7
    if chg then
        local arrow = (s.trend == "up" and ARROW_UP) or (s.trend == "down" and ARROW_DOWN) or ""
        parts[#parts + 1] = arrow .. MP.FormatPct(chg) .. " " .. L["7 j"]
    end
    local tag = st.tipFresh and freshTag(link, s.age) or ""
    if tag ~= "" then parts[#parts + 1] = tag end
    if #parts > 0 then tt:AddLine("   " .. table.concat(parts, "  "), 1, 1, 1, false) end
    return s.min, addCount(tt, s.min, count)
end

local WIN, LOSE, LABEL_DIM = "|cff40ff40", "|cffa0a0a0", "|cff9a9a9e"

-- détail des matériaux (Maj)
-- 1.2.2 : un résultat par ligne : « 75 %  Poussière étrange x1-2 » ... valeur de ce résultat
-- (quantité moyenne x prix du matériau), puis le prix unitaire en gris
local function matLines(tt, list)
    local DE = MP.DE
    tt:AddLine("  " .. LABEL_DIM .. L["Résultats possibles :"] .. "|r", 1, 1, 1, false)
    for i = 1, #list do
        local o = list[i]
        local info = DE:ItemInfo(o.id)
        local name = info and info.name or ("#" .. o.id)
        local qc = ITEM_QUALITY_COLORS and info and ITEM_QUALITY_COLORS[info.quality or 1]
        if qc and qc.hex then name = qc.hex .. name .. "|r" end
        local q = (o.minQ ~= o.maxQ) and (o.minQ .. "-" .. o.maxQ) or tostring(o.minQ)
        local pct = o.chance * 100
        local ptxt = (pct < 1 and pct > 0) and string.format("%.1f %%", pct) or string.format("%d %%", math.floor(pct + 0.5))
        local unit = DE:MatPrice(o.id)
        local right
        if unit then
            right = MP.FormatMoney(math.floor(unit * (o.meanQ or o.minQ or 1) + 0.5), true)
            if (o.maxQ or 1) > 1 then right = right .. DIM .. "  (" .. MP.FormatMoney(unit, true) .. DIM .. " /u)|r" end
        else
            right = "|cffff9933" .. L["prix manquant"] .. "|r"
        end
        tt:AddDoubleLine("   |cffffd200" .. ptxt .. "|r  " .. name .. DIM .. " x" .. q .. "|r", right, 1, 1, 1, 1, 1, 1)
    end
end

-- pour la fenêtre du marchand : résultats du DE d'un objet
function MP.AddDEOutcomes(tt, link)
    if not (MP.DE and link) then return end
    local _, _, list = MP.DE:GetValue(link)
    if list and #list > 0 then matLines(tt, list) end
end

-- bloc « Meilleur choix » : valeurs / meilleur + gain / avertissement de fraîcheur.
-- bound : objet lié connu (sac / équipé) -> pas de vente HV ; count : pile.
local function choiceLines(tt, link, bound, count, hasHeader)
    local DE = MP.DE
    if not DE then return end
    local st = MP.settings
    local cmp = DE:Compare(link, bound, count)
    local _, _, list, source, n = DE:GetValue(link)
    local notes = st.tipWarn and DE:Notices(cmp) or {}

    if not cmp.ahNet and not cmp.de then
        -- seul le marchand est possible : pas de bloc ; on signale juste un DE sans prix
        if st.tipCompare and cmp.disenchantable and cmp.deMissing then
            tt:AddLine(LABEL .. " " .. L["Désench."] .. " : |cffff9933" .. L["prix manquant"] .. "|r", 1, 1, 1, false)
        end
        -- avertissements (ex. pas de prix HV), avec l'étiquette Hammer & Dust (pas de bloc au-dessus)
        for i = 1, #notes do
            tt:AddLine(LABEL .. " |cff" .. DE:FreshColor(notes[i][2]) .. notes[i][1] .. "|r", 1, 1, 1, false)
        end
        return
    end

    -- 1.1.9 : sans ligne de prix HV au-dessus (objet lié...), on titre le bloc « Hammer & Dust »,
    -- mais seulement quand une ligne suit (tout peut être décoché)
    local function title()
        if not hasHeader then tt:AddLine(LABEL, 1, 1, 1, false) end
        hasHeader = true
    end
    -- ligne 1 : Marchand X   HV X   Désench. ~X (gagnant en vert vif, autres en gris)
    local parts = {}
    local function part(key, value, prefix, suffix)
        local col = (cmp.best == key) and WIN or LOSE
        parts[#parts + 1] = LABEL_DIM .. L[DE.CHOICE[key].label] .. "|r " .. col .. (prefix or "")
            .. DE:PlainMoney(value, true) .. "|r" .. (suffix or "")
    end
    if cmp.vendor then part("vendor", cmp.vendor) end
    if cmp.ahNet then part("ah", cmp.ahNet) end
    if cmp.de then
        local suffix = (source == "observed") and (DIM .. " " .. string.format(L["[%d DE]"], n or 0) .. "|r") or nil
        part("de", cmp.de, cmp.approx and "~" or nil, suffix)
    elseif cmp.disenchantable and cmp.deMissing then
        parts[#parts + 1] = LABEL_DIM .. L["Désench."] .. "|r |cffff9933" .. L["prix manquant"] .. "|r"
    end
    if st.tipCompare and #parts > 0 then
        title()
        tt:AddLine("  " .. table.concat(parts, "   "), 1, 1, 1, false)
    end

    -- ligne 2 : Meilleur : [icône] Vendre à l'HV  (+35s)
    local c = st.tipBest and cmp.best and DE.CHOICE[cmp.best]
    if c then
        local head = (cmp.count and cmp.count > 1) and string.format(L["Meilleur (x%d) :"], cmp.count) or L["Meilleur :"]
        local line = "  " .. LABEL_DIM .. head .. "|r |T" .. c.icon .. ":14:14|t " .. WIN .. L[c.verb] .. "|r"
        if cmp.gain and cmp.gain > 0 then
            line = line .. "  " .. DIM .. "(+" .. DE:PlainMoney(cmp.gain, true) .. ")|r"
        end
        title()
        tt:AddLine(line, 1, 1, 1, false)
    end

    -- lignes suivantes : avertissements (pas de données, vieux, undercut, peu de ventes)
    for i = 1, #notes do
        title()
        tt:AddLine("  |cff" .. DE:FreshColor(notes[i][2]) .. notes[i][1] .. "|r", 1, 1, 1, false)
    end

    if list and st.deDetailShift and IsShiftKeyDown() then
        title()
        matLines(tt, list)
    end
end

------------------------------------------------------------------------
-- Point d'entrée commun
-- done[tt] = état { unit = prix unitaire, countDone = bool } : lignes déjà ajoutées pour ce contenu
------------------------------------------------------------------------
local waiting = setmetatable({}, { __mode = "k" })     -- [tooltip] = { link, count, bound, late } : lignes masquées par la touche
local pendingTip = setmetatable({}, { __mode = "k" })  -- [tooltip] = objet attendu (pas encore en cache)
-- contenu effacé : l'objet attendu aussi, sinon son prix s'ajouterait à l'infobulle suivante (un sort, par ex.)
local function onCleared(tt) done[tt] = nil; waiting[tt] = nil; pendingTip[tt] = nil end

------------------------------------------------------------------------
-- Réglage tipKey : lignes visibles seulement en maintenant Maj, Ctrl ou Alt.
-- Avec Maj, le détail des matériaux (deDetailShift) vient donc en même temps que le reste.
------------------------------------------------------------------------
local KEYS = {
    shift = function() return IsShiftKeyDown() end,
    ctrl = function() return IsControlKeyDown() end,
    alt = function() return IsAltKeyDown() end,
}

-- nos propres fenêtres (Sacs, Prix, marchand) sont là pour ces chiffres : la touche n'y joue pas
local OWN = { "HammerAndDustFrame", "HammerAndDustMerchantFrame", "HammerAndDustMerchantDE" }
local function inOwnWindow(tt)
    local f = tt.GetOwner and tt:GetOwner()
    while f and f.GetParent and not (f.IsForbidden and f:IsForbidden()) do
        for i = 1, #OWN do if f == _G[OWN[i]] then return true end end
        f = f:GetParent()
    end
    return false
end

-- -> lignes à masquer ?, touche demandée ?
local function keyState(tt)
    local down = KEYS[MP.settings.tipKey]
    if not down or inOwnWindow(tt) then return false, false end
    return not down(), true
end

-- -> true si des lignes ont été ajoutées
local function process(tt, link, count, bound)
    if not tt or done[tt] or SKIP[tt] then return false end
    if tt.IsForbidden and tt:IsForbidden() then return false end
    local st = MP.settings
    if not st or not (st.tooltip or st.tooltipDE) then return false end
    if not link and tt.GetItem then
        local _, l = tt:GetItem()
        link = l
    end
    if type(link) ~= "string" or not link:find("item:", 1, true) then return false end
    if not hooked[tt] and tt.HookScript then
        hooked[tt] = true
        tt:HookScript("OnTooltipCleared", onCleared)
    end
    -- 1.1.8 : objet pas encore en cache (Dungeon Journal, lien de chat) : on réessaie à sa réception
    if MP.DE and not MP.DE:ItemInfo(link) then
        pendingTip[tt] = { link = link, count = count, bound = bound, tries = 0 }
        return false
    end
    pendingTip[tt] = nil
    -- objets gris ignorés (réglage)
    if st.ignoreGrey and MP.DE then
        local info = MP.DE:ItemInfo(link)
        if info and info.quality == 0 then return false end
    end
    local hide, keyed = keyState(tt)
    if hide then
        waiting[tt] = { link = link, count = count, bound = bound }
        return false
    end
    waiting[tt] = nil
    local state = { countDone = false, keyed = keyed }
    done[tt] = state
    local n0 = tt.NumLines and tt:NumLines() or 0
    if st.tooltip then state.unit, state.countDone = priceLine(tt, link, count) end
    local n1 = tt.NumLines and tt:NumLines() or 0
    if st.tooltipDE then choiceLines(tt, link, bound, count, n1 > n0) end
    return (tt.NumLines and tt:NumLines() or 0) > n0
end

local function bagInfo(bag, slot)
    if not (C_Container and C_Container.GetContainerItemInfo) then return nil end
    if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
    return C_Container.GetContainerItemInfo(bag, slot)
end

-- pile et lien du bouton de sac propriétaire (chemin processor, setter inconnu)
local function ownerBagInfo(tt)
    local owner = tt.GetOwner and tt:GetOwner()
    if not owner or not owner.GetBagID or not owner.GetID then return nil end
    return bagInfo(owner:GetBagID(), owner:GetID())
end

-- objet lié d'après la donnée d'infobulle (guid -> ItemLocation), si l'API existe
local function boundFromData(data)
    if not (data and type(data.guid) == "string") then return nil end
    if not (C_Item and C_Item.GetItemLocation and C_Item.IsBound) then return nil end
    -- 1.2.3 : IsValid peut lever une erreur (objet qui vient de disparaître) -> protégé
    local ok, bound = pcall(function()
        local loc = C_Item.GetItemLocation(data.guid)
        if not loc or (loc.IsValid and not loc:IsValid()) then return nil end
        return C_Item.IsBound(loc)
    end)
    if ok then return bound end
    return nil
end

------------------------------------------------------------------------
-- Option « hideSellPrice » : retire la ligne « Prix de vente » du jeu (Hammer & Dust affiche déjà le marchand).
-- 1) ligne native : un pré-appel de ligne qui renvoie true la saute ;
-- 2) si un autre addon (Bagnon) l'a déjà remplacée par du texte, on vide ce texte après coup.
------------------------------------------------------------------------
local function hideSellOn()
    return MP.db and MP.db.settings and MP.db.settings.hideSellPrice and true or false
end

if TooltipDataProcessor and TooltipDataProcessor.AddLinePreCall and Enum and Enum.TooltipDataLineType
    and Enum.TooltipDataLineType.SellPrice then
    TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.SellPrice, function()
        if hideSellOn() then return true end
    end)
end

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

-- vide les lignes texte « Prix de vente : ... » (et « Minimum / Maximum » qui suivent) ; renvoie true si modifié
local function stripSellPrice(tt)
    if not hideSellOn() or not SELL_PRICE then return false end
    local name = tt.GetName and tt:GetName()
    if not name or not tt.NumLines then return false end
    local head = SELL_PRICE .. ":"
    local sub1 = MINIMUM and ("    " .. MINIMUM .. ":")
    local sub2 = MAXIMUM and ("    " .. MAXIMUM .. ":")
    local changed, inBlock = false, false
    for i = 1, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if type(text) == "string" and not isSecret(text) then
            local hit = text:sub(1, #head) == head
                or (inBlock and ((sub1 and text:sub(1, #sub1) == sub1) or (sub2 and text:sub(1, #sub2) == sub2)))
            if hit then
                fs:SetText("")
                local right = _G[name .. "TextRight" .. i]
                if right then right:SetText("") end
                changed = true
            end
            inBlock = hit
        else
            inBlock = false
        end
    end
    return changed
end

------------------------------------------------------------------------
-- Option « shortTradeTimer » : le long texte bleu « You may trade this item with players that were also
-- eligible... for the next 3 hrs 4 min » devient « Échangeable avec le groupe : 3 hrs 4 min ».
------------------------------------------------------------------------
local tradePattern
local function buildTradePattern()
    if tradePattern ~= nil then return tradePattern end
    tradePattern = false
    local fmt = _G.BIND_TRADE_TIME_REMAINING
    if type(fmt) == "string" and fmt:find("%%s") then
        local a, b = fmt:find("%%s")
        local function esc(s) return (s:gsub("([%(%)%.%[%]%*%+%-%?%^%$%%])", "%%%1")) end
        tradePattern = "^" .. esc(fmt:sub(1, a - 1)) .. "(.-)" .. esc(fmt:sub(b + 1)) .. "$"
    end
    return tradePattern
end

local function shortenTradeTimer(tt)
    local s = MP.db and MP.db.settings
    if not (s and s.shortTradeTimer) then return false end
    local name = tt.GetName and tt:GetName()
    if not name or not tt.NumLines then return false end
    local pat = buildTradePattern()
    local changed = false
    for i = 1, tt:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if type(text) == "string" and not isSecret(text) then
            local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local left = pat and plain:match(pat)
            if not left and plain:find("^You may trade this item") then
                left = plain:match("for the next (.-)%.?$") or plain:match("for the next (.-)%.")
            end
            if left then
                fs:SetText(L["Échangeable avec le groupe : %s"]:format(left))
                changed = true
            end
        end
    end
    return changed
end

local function onProcessor(tt, data)
    if not tt or (tt.IsForbidden and tt:IsForbidden()) then return end
    local link
    if tt.GetItem then
        local _, l = tt:GetItem()
        link = l
    end
    if not link and data and type(data.hyperlink) == "string" then link = data.hyperlink end
    if not link and data and type(data.id) == "number" then
        local info = MP.DE and MP.DE:ItemInfo(data.id)
        link = info and info.link
    end
    local ci = ownerBagInfo(tt)
    local bound = boundFromData(data)
    if bound == nil and ci then bound = ci.isBound end
    -- le post-call passe avant le Show du setter : pas de :Show() ici
    stripSellPrice(tt)
    shortenTradeTimer(tt)
    process(tt, link, ci and ci.stackCount, bound)
end

------------------------------------------------------------------------
-- Accroches des setters. Elles passent APRÈS le Show interne du setter :
-- - processor absent : on ajoute les lignes puis :Show() pour redimensionner ;
-- - processor déjà passé : on ajoute seulement la ligne « xN » qu'il ne pouvait pas connaître
--   (marchand, butin), puis :Show(). Aucun :Show() si rien n'est ajouté.
------------------------------------------------------------------------
local function hookSetter(tt, method, getCount, getLink, getBound)
    if not tt or type(tt[method]) ~= "function" then return end
    hooksecurefunc(tt, method, function(self, ...)
        if self.IsForbidden and self:IsForbidden() then return end
        local count = getCount and getCount(...)
        local state = done[self]
        if state then
            if not state.countDone and addCount(self, state.unit, count) then
                state.countDone = true
                self:Show()
            end
            return
        end
        -- masquée par la touche, processor déjà passé : on retient la pile qu'il ne pouvait pas connaître
        if waiting[self] then
            waiting[self].late = count
            return
        end
        local link = getLink and getLink(...)
        local bound = getBound and getBound(...)
        local stripped = stripSellPrice(self)
        if shortenTradeTimer(self) then stripped = true end
        if process(self, link, count, bound) or stripped then self:Show() end
    end)
end

local function bagCount(bag, slot)
    local ci = bagInfo(bag, slot)
    return ci and ci.stackCount
end

local function bagBound(bag, slot)
    local ci = bagInfo(bag, slot)
    return ci and ci.isBound
end

-- objet équipé du joueur : lié
local function invBound(unit) return unit == "player" or nil end

local function lootCount(slot)
    if not GetLootSlotInfo or type(slot) ~= "number" then return nil end
    local _, _, qty = GetLootSlotInfo(slot)
    return qty
end

local function merchantCount(index)
    if type(index) ~= "number" then return nil end
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        return info and info.stackCount
    end
    if GetMerchantItemInfo then
        local _, _, _, qty = GetMerchantItemInfo(index)
        return qty
    end
    return nil
end

local function linkArg(link) if type(link) == "string" then return link end end
local function idArg(id)
    if type(id) ~= "number" then return nil end
    local info = MP.DE and MP.DE:ItemInfo(id)
    return info and info.link
end

-- objet reçu : complète les infobulles encore ouvertes sur cet objet
local function onItemInfo(_, itemID)
    for tt, p in pairs(pendingTip) do
        local still = tt:IsShown() and not done[tt]
        local _, cur = tt.GetItem and tt:GetItem()
        if still and cur and MP.ItemIDFromLink(cur) ~= MP.ItemIDFromLink(p.link) then still = false end
        if not still then
            pendingTip[tt] = nil
        elseif not itemID or MP.ItemIDFromLink(p.link) == itemID then
            p.tries = p.tries + 1
            if MP.DE:ItemInfo(p.link) then
                pendingTip[tt] = nil
                stripSellPrice(tt)
                shortenTradeTimer(tt)
                if process(tt, p.link, p.count, p.bound) then tt:Show() end
            elseif p.tries >= 5 then
                pendingTip[tt] = nil
            end
        end
    end
end

-- touche relâchée : le jeu ne sait pas retirer une ligne, on lui redemande donc la même infobulle.
-- Un seul contenu ordinaire : on rejoue son setter (chemin sûr du jeu, nos accroches repassent) ; sinon sa
-- reconstruction. Refus ou client sans ces fonctions : nos lignes restent jusqu'au prochain survol.
-- Une ligne écrite à la main par un autre addon après le setter se perd ici, comme quand le jeu reconstruit lui-même.
local function rebuild(tt)
    local list = tt.infoList
    local info = type(list) == "table" and list[1]
    if not info or info.append then return end      -- append : infobulle commencée à la main, tout serait effacé
    local get, args = info.getterName, info.getterArgs
    local set = type(get) == "string" and tt[(get:gsub("^Get", "Set"))]
    local custom = info.excludeLines or info.linePreCall or info.linePostCall or info.tooltipPostCall
        or info.rebuildPreCall or info.rebuildPostCall or info.backdropStyle
    -- infobulle de lien du chat : redonner le même lien à son setter la ferme
    if #list == 1 and set and args and not custom and tt ~= ItemRefTooltip then
        set(tt, unpack(args, 1, args.n))
    elseif tt.RebuildFromTooltipInfo then
        tt:RebuildFromTooltipInfo()
    end
end

local function onModifier()
    local down = KEYS[MP.settings.tipKey]
    if not down then return end
    local tips = {}
    if down() then
        for tt in pairs(waiting) do tips[#tips + 1] = tt end
        for _, tt in ipairs(tips) do
            local p = waiting[tt]
            local _, cur
            if tt.GetItem then _, cur = tt:GetItem() end
            if tt:IsShown() and not isSecret(cur) and (not cur or MP.ItemIDFromLink(cur) == MP.ItemIDFromLink(p.link)) then
                local added = process(tt, p.link, p.count, p.bound)
                local state = done[tt]
                if state and not state.countDone and addCount(tt, state.unit, p.late) then
                    state.countDone, added = true, true
                end
                if added then tt:Show() end
            end
        end
    else
        for tt, state in pairs(done) do if state.keyed and tt:IsShown() then tips[#tips + 1] = tt end end
        for _, tt in ipairs(tips) do pcall(rebuild, tt) end
    end
end

MP:On("READY", function()
    MP:RegisterEvent("GET_ITEM_INFO_RECEIVED", onItemInfo)
    MP:RegisterEvent("MODIFIER_STATE_CHANGED", onModifier)
    if ShoppingTooltip1 then SKIP[ShoppingTooltip1] = true end
    if ShoppingTooltip2 then SKIP[ShoppingTooltip2] = true end

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
        and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onProcessor)
    end

    hookSetter(GameTooltip, "SetBagItem", bagCount, nil, bagBound)
    hookSetter(GameTooltip, "SetInventoryItem", nil, nil, invBound)
    hookSetter(GameTooltip, "SetHyperlink", nil, linkArg)
    hookSetter(GameTooltip, "SetItemByID", nil, idArg)
    hookSetter(GameTooltip, "SetAuctionItem")
    hookSetter(GameTooltip, "SetMerchantItem", merchantCount)
    hookSetter(GameTooltip, "SetLootItem", lootCount)
    hookSetter(ItemRefTooltip, "SetHyperlink", nil, linkArg)
end)
