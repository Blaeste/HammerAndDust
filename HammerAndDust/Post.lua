-- Hammer & Dust : fenêtre « Mettre en vente » (1.4.0).
-- Ouverte par un clic gauche sur un objet de l'onglet Sacs, hôtel des ventes ouvert.
-- 1.4.8 : prix proposé = toujours 1 cuivre sous le plus bas du dernier scan. On ne corrige plus le prix,
-- on prévient : undercut anormal, sous le plancher (marchand / désench.), peu d'annonces, scan ancien.
-- Rien n'est posté sans le clic « Mettre en vente » (les fonctions de l'HV exigent de toute façon un clic).
local ADDON, MP = ...
local L = MP.L
local Kit = MP.UIKit

local P = {}
MP.Post = P

local W, H = 330, 340
local GOLD_LETTERS = 8                               -- chiffres de la case « or » (plafond du jeu : 9 999 999 po)
local MAX_PRICE = 10 ^ GOLD_LETTERS * 10000 - 1      -- au-delà, la case couperait le nombre (prix 10 fois trop bas)
-- durées : le nombre d'heures vient du texte du jeu (Forever : 2 / 8 / 24 h ; ailleurs 12 / 24 / 48 h)
local DURATIONS = {}
for i, text in ipairs({ _G.AUCTION_DURATION_ONE or "", _G.AUCTION_DURATION_TWO or "", _G.AUCTION_DURATION_THREE or "" }) do
    local hours = text:match("%d+") or (MP.IsForever and { 2, 8, 24 } or { 12, 24, 48 })[i]
    DURATIONS[i] = { i, hours .. " h" }
end
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local AH = C_AuctionHouse

------------------------------------------------------------------------
-- Prix conseillé
------------------------------------------------------------------------
local function cutRate()
    local c = tonumber(MP.settings and MP.settings.ahCut) or 0.05
    if c < 0 or c >= 1 then c = 0.05 end
    return c
end

local function summaryFor(link)
    if not (MP.Stats and MP.Stats.Summary and MP.DB and MP.DB.KeyFromLink) then return nil end
    local base, variant = MP.DB:KeyFromLink(link)
    return (variant and MP.Stats:Summary(variant)) or (base and MP.Stats:Summary(base))
end

-- -> prix unitaire conseillé, texte d'explication, plancher unitaire, résumé
function P:Suggest(link, count, bound)
    count = max(1, count or 1)
    local info = MP.DE and MP.DE:ItemInfo(link)
    local cut = cutRate()
    local vendorU = info and info.sellPrice or 0
    local deU = 0
    if MP.Merchant and MP.Merchant.IsEnchanter and MP.Merchant.IsEnchanter() then
        local cmp = MP.DE:Compare(link, bound, 1)
        deU = cmp.de or 0
    end
    local floorU = ceil(max(vendorU, deU) / (1 - cut))
    local s = summaryFor(link)
    local price, why
    if s and (s.min or 0) > 0 then
        why = L["1 cuivre sous le plus bas du dernier scan"]
        price = max(1, s.min - 1)
        if s.age and s.age > 0 then
            why = why .. "  " .. string.format(L["(scan il y a %d j)"], s.age)
        end
    else
        price = max(1, floorU)
        why = L["pas de prix HV : plancher marchand / désench., à vérifier"]
    end
    return price, why, floorU, s
end

------------------------------------------------------------------------
-- Objet : statut marchandise (commodity) ou objet, quantité postable
------------------------------------------------------------------------
local function itemLocation(e)
    if not (ItemLocation and ItemLocation.CreateFromBagAndSlot) then return nil end
    local loc = ItemLocation:CreateFromBagAndSlot(e.bag, e.slot)
    if loc and loc.IsValid and not loc:IsValid() then return nil end
    return loc
end

local function isCommodity(loc, info)
    if AH and AH.GetItemCommodityStatus and Enum and Enum.ItemCommodityStatus then
        local ok, st = pcall(AH.GetItemCommodityStatus, loc)
        if ok and st == Enum.ItemCommodityStatus.Commodity then return true end
        if ok and st == Enum.ItemCommodityStatus.Item then return false end
    end
    -- statut inconnu : objet empilable = marchandise
    local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local stack = info and GII and select(8, GII(info.id))
    return (tonumber(stack) or 1) > 1
end

local function availableCount(loc, fallback)
    if AH and AH.GetAvailablePostCount then
        local ok, n = pcall(AH.GetAvailablePostCount, loc)
        if ok and type(n) == "number" and n > 0 then return n end
    end
    return fallback or 1
end

local function deposit(self)
    local e = self.entry
    if not (e and AH) then return nil end
    local q, d = self:Quantity(), self.duration
    local ok, v
    if self.commodity and AH.CalculateCommodityDeposit then
        ok, v = pcall(AH.CalculateCommodityDeposit, e.id, d, q)
    elseif AH.CalculateItemDeposit then
        local loc = itemLocation(e)
        if loc then ok, v = pcall(AH.CalculateItemDeposit, loc, d, q) end
    end
    if ok and type(v) == "number" then return v end
    return nil
end

------------------------------------------------------------------------
-- Saisie du prix : or / argent / cuivre
------------------------------------------------------------------------
-- case du jeu ; coin = place de la pièce, dans la case comme dans l'onglet « Vendre »
local function numBox(parent, width, maxLetters, coin)
    local b = Kit.Edit(parent, width, 22)
    b:SetTextInsets(7, coin and 20 or 7, 0, 0)
    b:SetNumeric(true)
    b:SetMaxLetters(maxLetters)
    b:SetJustifyH("RIGHT")
    b:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    b:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    b:SetScript("OnTextChanged", function(_, user) if user then P:Invalidate(); P:Update() end end)
    -- comme les cases du jeu : cliquer sélectionne tout, taper remplace
    b:SetScript("OnEditFocusGained", function(s) s:HighlightText() end)
    b:SetScript("OnEditFocusLost", function(s) s:HighlightText(0, 0) end)
    return b
end

local function coinLabel(parent, box, tex)
    local t = box:CreateTexture(nil, "ARTWORK")
    t:SetSize(12, 12)
    t:SetPoint("RIGHT", box, "RIGHT", -6, 0)
    t:SetTexture(tex)
    return t
end

function P:SetPrice(copper)
    copper = min(MAX_PRICE, max(0, floor(copper or 0)))
    self.gold:SetText(tostring(floor(copper / 10000)))
    self.silver:SetText(tostring(floor(copper / 100) % 100))
    self.copper:SetText(tostring(copper % 100))
end

function P:Price()
    local g = tonumber(self.gold:GetText()) or 0
    local s = tonumber(self.silver:GetText()) or 0
    local c = tonumber(self.copper:GetText()) or 0
    return g * 10000 + s * 100 + c
end

function P:Quantity()
    local q = tonumber(self.qty:GetText()) or 1
    return max(1, min(self.maxQty or 1, floor(q)))
end

------------------------------------------------------------------------
-- Fenêtre
------------------------------------------------------------------------
local function build()
    local f = CreateFrame("Frame", "HammerAndDustPostFrame", UIParent)
    f:SetSize(W, H)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    Kit.Window(f, 4)
    tinsert(UISpecialFrames, "HammerAndDustPostFrame")   -- Échap ferme

    local title = Kit.Title(f.chrome, 12)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -3)
    title:SetText(L["Hammer & Dust - Mettre en vente"])
    local close = Kit.Close(f.chrome, 22)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 1, 4)
    close:SetScript("OnClick", function() f:Hide() end)

    local icon = Kit.Icon(f, 30)
    icon:SetPoint("TOPLEFT", 10, -33)
    f.icon = icon
    local name = Kit.Title(f, 12)
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    name:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f.name = name
    local market = Kit.Text(f, 10, Kit.C.mut[1], Kit.C.mut[2], Kit.C.mut[3])
    market:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    market:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f.market = market

    -- prix unitaire
    local y = -74
    local lp = Kit.Title(f, 10)
    lp:SetPoint("TOPLEFT", 10, y - 3)
    lp:SetText(L["Prix unitaire :"])
    P.gold = numBox(f, 76, GOLD_LETTERS, true)
    P.gold:SetPoint("TOPLEFT", 98, y)
    coinLabel(f, P.gold, "Interface\\MoneyFrame\\UI-GoldIcon")
    P.silver = numBox(f, 42, 2, true)
    P.silver:SetPoint("LEFT", P.gold, "RIGHT", 3, 0)
    coinLabel(f, P.silver, "Interface\\MoneyFrame\\UI-SilverIcon")
    P.copper = numBox(f, 42, 2, true)
    P.copper:SetPoint("LEFT", P.silver, "RIGHT", 3, 0)
    coinLabel(f, P.copper, "Interface\\MoneyFrame\\UI-CopperIcon")
    local why = Kit.Text(f, 10, 0.55, 0.8, 1)
    why:SetPoint("TOPLEFT", 10, y - 24)
    why:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f.why = why
    local reset = Kit.Button(f, L["Conseillé"], nil, 17)
    reset:FitWidth(10)
    reset:SetPoint("TOPRIGHT", -10, y - 2)
    reset:SetScript("OnClick", function() P:SetPrice(P.suggested); P:Invalidate(); P:Update() end)

    -- quantité
    y = y - 46
    local lq = Kit.Title(f, 10)
    lq:SetPoint("TOPLEFT", 10, y - 3)
    lq:SetText(L["Quantité :"])
    P.qty = numBox(f, 46, 6)
    P.qty:SetPoint("TOPLEFT", 98, y)
    local maxB = Kit.Button(f, L["Max"], nil, 16)
    maxB:SetPoint("LEFT", P.qty, "RIGHT", 8, 0)
    maxB:SetScript("OnClick", function() P.qty:SetText(tostring(P.maxQty or 1)); P:Invalidate(); P:Update() end)
    local avail = Kit.Text(f, 10, Kit.C.mut[1], Kit.C.mut[2], Kit.C.mut[3])
    avail:SetPoint("LEFT", maxB, "RIGHT", 8, 0)
    f.avail = avail

    -- durée
    y = y - 28
    local ld = Kit.Title(f, 10)
    ld:SetPoint("TOPLEFT", 10, y - 3)
    ld:SetText(L["Durée :"])
    f.durButtons = {}
    local prev
    for i, d in ipairs(DURATIONS) do
        local b = Kit.Button(f, d[2], 44, 18)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 98, y) end
        b:SetScript("OnClick", function()
            P.duration = d[1]
            MP.settings.postDuration = d[1]
            P:Invalidate()
            P:Update()
        end)
        b.dur = d[1]
        f.durButtons[i] = b
        prev = b
    end

    -- récapitulatif
    y = y - 30
    local sum = Kit.Text(f, 11)
    sum:SetPoint("TOPLEFT", 10, y)
    sum:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    sum:SetJustifyV("TOP")
    sum:SetWordWrap(true)
    sum:SetSpacing(3)
    f.sum = sum
    local warn = Kit.Text(f, 10, 1, 0.55, 0.3)
    warn:SetPoint("BOTTOMLEFT", 10, 42)
    warn:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    warn:SetWordWrap(true)
    f.warn = warn

    local post = Kit.Button(f, L["Mettre en vente"], 150, 23, "red")
    post:SetPoint("BOTTOMRIGHT", -10, 10)
    post:SetScript("OnClick", function() P:Confirm() end)
    f.post = post
    local cancel = Kit.Button(f, L["Annuler"], 90, 23)
    cancel:SetPoint("RIGHT", post, "LEFT", -8, 0)
    cancel:SetScript("OnClick", function() f:Hide() end)
    f:SetScript("OnHide", function()
        P.entry, P.warning, P.needConfirm, P.last = nil, nil, nil, nil
        for _, b in ipairs({ P.gold, P.silver, P.copper, P.qty }) do b:ClearFocus() end
    end)
    return f
end

-- avertissements sur le prix saisi (mis à jour à chaque frappe) ; ils n'empêchent pas de vendre
function P:Warnings(unit)
    local out, s, st = {}, self.summary, MP.settings or {}
    if unit <= 0 then return { L["Indique un prix."] } end
    if unit < (self.floorU or 0) then
        out[#out + 1] = string.format(L["! Sous le plancher (%s) : le marchand ou le désenchantement rapporte plus."],
            MP.FormatMoney(self.floorU, true))
    end
    if s and (s.min or 0) > 0 then
        local pct = tonumber(st.undercutPct) or 0
        local med = tonumber(s.med) or 0
        if pct > 0 and med > 0 and unit < med * (1 - pct / 100) then
            out[#out + 1] = string.format(L["! Undercut : %d %% sous la médiane (%s)."],
                floor((1 - unit / med) * 100 + 0.5), MP.FormatMoney(med, true))
        end
        local low, lots = tonumber(st.lowVolume) or 0, tonumber(s.sel) or 0
        if low > 0 and lots > 0 and lots < low then
            out[#out + 1] = lots == 1 and L["! Peu de ventes (1 annonce) : prix peu fiable"]
                or string.format(L["! Peu de ventes (%d annonces) : prix peu fiable"], lots)
        end
        if (s.age or 0) >= 1 then
            out[#out + 1] = string.format(L["! Prix vieux de %d j : refais un scan avant de vendre."], s.age)
        end
    end
    return out
end

function P:Update()
    local f, e = self.frame, self.entry
    if not (f and e) then return end
    for _, b in ipairs(f.durButtons) do Kit.SetActive(b, b.dur == self.duration) end
    local unit, q = self:Price(), self:Quantity()
    if not self.qty:HasFocus() and self.qty:GetText() ~= tostring(q) then self.qty:SetText(tostring(q)) end
    local total = unit * q
    local cut = floor(total * cutRate() + 0.5)
    local dep = deposit(self)
    local lines = {}
    lines[#lines + 1] = string.format(L["Total : %s   Commission HV (%d %%) : %s"], MP.FormatMoney(total, true),
        floor(cutRate() * 100 + 0.5), MP.FormatMoney(cut, true))
    lines[#lines + 1] = string.format(L["Dépôt : %s  (rendu si vendu, perdu sinon)"],
        dep and MP.FormatMoney(dep, true) or L["inconnu"])
    lines[#lines + 1] = "|cff40ff40" .. string.format(L["Net si vendu : %s"], MP.FormatMoney(total - cut, true)) .. "|r"
    f.sum:SetText(table.concat(lines, "\n"))
    -- message du jeu en premier, les avertissements restent visibles dessous
    local w = self:Warnings(unit)
    if self.warning then table.insert(w, 1, self.warning) end
    f.warn:SetText(table.concat(w, "\n"))
    f.post:SetEnabled(unit > 0 and MP.ahOpen and not self.posting and true or false)
end

-- e : entrée de l'onglet Sacs { link, id, bag, slot, count, bound, icon, name, quality }
function P:Open(e)
    if not e then return end
    if not MP.ahOpen then
        MP:Print(L["Ouvre l'hôtel des ventes pour mettre un objet en vente."])
        return
    end
    if e.bound then
        MP:Print(L["%s est lié : il ne peut pas être vendu à l'HV."], e.link or e.name or "?")
        return
    end
    if MP.IsExcluded(e.id) then
        MP:Print(L["%s est exclu : clic du milieu pour le remettre avant de le vendre."], e.link or e.name or "?")
        return
    end
    if not (AH and (AH.PostItem or AH.PostCommodity)) then
        MP:Print(L["Mise en vente indisponible sur ce client."])
        return
    end
    local loc = itemLocation(e)
    if not loc or C_Container.GetContainerItemLink(e.bag, e.slot) ~= e.link then
        MP:Print(L["Objet déplacé : la liste des sacs se met à jour."])
        if MP.UI and MP.UI.deList then MP.UI.deList:Refresh() end
        return
    end
    if self.inFlight and GetTime() < self.inFlight then
        MP:Print(L["Une mise en vente est en cours, patiente un instant."])
        return
    end
    self.frame = self.frame or build()
    local f = self.frame
    local info = MP.DE:ItemInfo(e.link)
    self.entry = e
    self.warning, self.needConfirm, self.last = nil, nil, nil
    self.posting = nil
    self.commodity = isCommodity(loc, info)
    self.maxQty = availableCount(loc, e.count)
    self.duration = tonumber(MP.settings.postDuration) or 2
    local price, why, floorU, s = self:Suggest(e.link, e.count, e.bound)
    self.suggested, self.floorU, self.summary = price, floorU, s
    f.icon:SetItem(e.icon or (info and info.icon), e.quality)
    f.name:SetText("|cff" .. Kit.Hex({ Kit.Quality(e.quality or 1) }) .. (e.name or (info and info.name) or "?") .. "|r")
    if s and (s.min or 0) > 0 then
        f.market:SetText(string.format(L["Marché : plus bas %s, médiane %s, %s en vente"],
            MP.FormatMoney(s.min, true), MP.FormatMoney(s.med or 0, true), MP.FormatCount(s.qty or 0)))
    else
        f.market:SetText(L["Aucun prix HV connu pour cet objet."])
    end
    f.why:SetText(why)
    f.avail:SetText(string.format(L["(%d dans les sacs)"], self.maxQty))
    self:SetPrice(price)
    self.qty:SetText(tostring(min(self.maxQty, e.count or 1)))
    f:Show()
    self:Update()
end

-- toute modification annule une confirmation demandée par le jeu
function P:Invalidate()
    if self.needConfirm then
        self.needConfirm, self.last, self.warning = nil, nil, nil
    end
end

local token = 0
local function startPosting(self)
    self.posting = true
    self.inFlight = GetTime() + 10
    token = token + 1
    local mine = token
    -- secours : sans réponse du serveur en 10 s, on débloque
    C_Timer.After(10, function()
        if token == mine and P.posting then
            P.posting, P.inFlight = nil, nil
            P.warning = L["Pas de réponse du serveur : vérifie l'onglet Enchères avant de réessayer."]
            P:Update()
        end
    end)
end

local function stopPosting(self, warning)
    self.posting, self.inFlight = nil, nil
    token = token + 1
    if warning then self.warning = warning end
    self:Update()
end

-- le clic du joueur : seul endroit qui poste (ou confirme après un avertissement du jeu)
function P:Confirm()
    local e = self.entry
    if not e or self.posting then return end
    if not MP.ahOpen then self.warning = L["Hôtel des ventes fermé."]; self:Update(); return end
    local loc = itemLocation(e)
    if not loc or C_Container.GetContainerItemLink(e.bag, e.slot) ~= e.link then
        self.needConfirm, self.last = nil, nil
        self.warning = L["Objet déplacé : ferme et rouvre depuis l'onglet Sacs."]
        self:Update()
        return
    end
    self.maxQty = availableCount(loc, self.maxQty)
    local unit, q, d = self:Price(), self:Quantity(), self.duration
    if unit <= 0 then return end
    local a = self.last
    local confirming = self.needConfirm and a and a.unit == unit and a.q == q and a.d == d
        and a.bag == e.bag and a.slot == e.slot and a.link == e.link
    self.needConfirm = nil
    self.warning = nil
    self.last = { bag = e.bag, slot = e.slot, link = e.link, q = q, d = d, unit = unit, commodity = self.commodity }
    startPosting(self)
    local ok, err
    if confirming then
        if self.commodity and AH.ConfirmPostCommodity then
            ok, err = pcall(AH.ConfirmPostCommodity, loc, d, q, unit)
        elseif AH.ConfirmPostItem then
            ok, err = pcall(AH.ConfirmPostItem, loc, d, q, nil, unit)
        else
            ok, err = false, "ConfirmPost"
        end
    elseif self.commodity and AH.PostCommodity then
        ok, err = pcall(AH.PostCommodity, loc, d, q, unit)
    else
        -- objet : une vente par exemplaire, prix d'achat immédiat = prix unitaire, pas d'enchère
        ok, err = pcall(AH.PostItem, loc, d, q, nil, unit)
    end
    if not ok then
        self.last = nil
        stopPosting(self, L["Le jeu a refusé la mise en vente : "] .. tostring(err))
        return
    end
    self:Update()
end

------------------------------------------------------------------------
-- Événements de l'HV
------------------------------------------------------------------------
MP:On("READY", function()
    MP:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED", function()
        local f, e = P.frame, P.entry
        if not (f and f:IsShown() and P.posting) then return end
        local a = P.last or {}
        MP:Print(L["Mis en vente : %s x%d à %s pièce."], a.link or (e and e.link) or "?", a.q or 0, MP.FormatMoney(a.unit or 0, true))
        P.posting, P.inFlight = nil, nil
        f:Hide()
        C_Timer.After(0.5, function()
            if MP.UI and MP.UI.deList and MP.UI.deList.Refresh then MP.UI.deList:Refresh() end
        end)
    end)
    MP:RegisterEvent("AUCTION_HOUSE_POST_WARNING", function()
        local f = P.frame
        if not (f and f:IsShown()) then return end
        P.needConfirm = true
        stopPosting(P, L["Le jeu demande une confirmation : clique encore sur Mettre en vente."])
    end)
    MP:RegisterEvent("AUCTION_HOUSE_POST_ERROR", function()
        if not (P.frame and P.frame:IsShown()) then return end
        P.last = nil
        stopPosting(P, L["Le jeu a refusé la mise en vente."])
    end)
    -- erreur affichée par le jeu pendant un envoi : on la reprend dans la fenêtre
    MP:RegisterEvent("UI_ERROR_MESSAGE", function(_, _, msg)
        if P.posting and P.frame and P.frame:IsShown() and type(msg) == "string" then
            P.last = nil
            stopPosting(P, msg)
        end
    end)
    MP:On("AH_CLOSED", function() if P.frame then P.frame:Hide() end end)
end)
