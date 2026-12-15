-- Hammer & Dust : fenêtre collée au marchand (1.2.0).
-- - « À vendre au marchand » : objets des sacs dont le meilleur choix est le marchand ; clic = vendre,
--   clic droit = ne jamais vendre, bouton « Tout vendre ».
-- - « À désenchanter » (enchanteurs seulement) : objets dont le meilleur choix est le désenchantement ;
--   l'icône est un bouton sécurisé (/cast Désenchantement + /use sac emplacement) : un clic = un DE.
local ADDON, MP = ...
local L = MP.L
local Kit = MP.UIKit

local M = {}
MP.Merchant = M

local W = 270
local ROW_H = 22
local DE_ROWS = 6
local SELL_DELAY = 0.2           -- s entre deux ventes (le serveur n'aime pas les rafales)
local PAD = 8

local floor = math.floor

------------------------------------------------------------------------
-- Enchanteur ? (sort Désenchantement connu) et rang du métier si le client le donne
------------------------------------------------------------------------
local function knowsDisenchant()
    local id = MP.DEData and MP.DEData.SPELL_DISENCHANT or 13262
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, id)
        if ok and known then return true end
    end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    return false
end

M.IsEnchanter = knowsDisenchant

local function enchantingRank()
    if GetProfessions and GetProfessionInfo then
        local list = { GetProfessions() }
        for i = 1, 2 do
            local idx = list[i]
            if idx then
                local _, _, rank, _, _, _, skillLine = GetProfessionInfo(idx)
                if skillLine == 333 then return rank end
            end
        end
    end
    return nil
end

-- compétence requise (tables vanilla, par niveau d'objet) : indicatif, n'empêche pas le clic
local function requiredSkill(ilvl)
    ilvl = ilvl or 0
    if ilvl <= 20 then return 1 end
    if ilvl <= 25 then return 25 end
    if ilvl > 65 then return 275 end
    return 50 + floor((ilvl - 26) / 5) * 25
end

local function spellName()
    local id = MP.DEData and MP.DEData.SPELL_DISENCHANT or 13262
    if C_Spell and C_Spell.GetSpellName then
        local n = C_Spell.GetSpellName(id)
        if n then return n end
    end
    if GetSpellInfo then
        local n = GetSpellInfo(id)
        if n then return n end
    end
    return "Disenchant"
end

local function neverSell()
    MP.db.neverSell = MP.db.neverSell or {}
    return MP.db.neverSell
end

------------------------------------------------------------------------
-- Lecture des sacs
------------------------------------------------------------------------
local function collect(isEnchanter)
    local sell, de = {}, {}
    local sellTotal = 0
    if not (C_Container and C_Container.GetContainerNumSlots and MP.DE) then return sell, de, 0 end
    local never = neverSell()
    local opts = (not isEnchanter) and { noDE = true } or nil
    for _, bag in ipairs(MP.BagIDs()) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local ci = C_Container.GetContainerItemInfo(bag, slot)
            if ci and ci.hyperlink and not ci.hasNoValue then
                local info = MP.DE:ItemInfo(ci.hyperlink)
                if info and info.sellPrice > 0 and not never[info.id] then
                    local count = ci.stackCount or 1
                    local cmp = MP.DE:Compare(ci.hyperlink, ci.isBound, count, opts)
                    local e = { bag = bag, slot = slot, link = ci.hyperlink, icon = ci.iconFileID or info.icon,
                        count = count, info = info, cmp = cmp, quality = ci.quality or info.quality }
                    if info.quality == 0 or cmp.best == "vendor" then
                        e.value = cmp.vendor or info.sellPrice * count
                        sell[#sell + 1] = e
                        sellTotal = sellTotal + e.value
                    elseif isEnchanter and cmp.best == "de" then
                        e.value = cmp.de
                        de[#de + 1] = e
                    end
                end
            end
        end
    end
    table.sort(sell, function(a, b) return (a.value or 0) > (b.value or 0) end)
    table.sort(de, function(a, b) return (a.value or 0) > (b.value or 0) end)
    return sell, de, sellTotal
end

------------------------------------------------------------------------
-- Construction
------------------------------------------------------------------------
local function qualityHex(q)
    return "|cff" .. Kit.Hex({ Kit.Quality(q) })
end

local function showBagTip(owner, e)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(e.bag, e.slot)
    GameTooltip:Show()
end

local function makeRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(ROW_H)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetBlendMode("ADD")
    if not Kit.AtlasCrop(hl, "auctionhouse-ui-row-highlight", 0, 1, 0, 1) then hl:SetColorTexture(0.1, 0.2, 0.6, 0.3) end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW_H - 4, ROW_H - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.value = Kit.Text(r, 10, 0.4, 1, 0.4)
    r.value:SetPoint("RIGHT", -4, 0)
    r.value:SetJustifyH("RIGHT")
    r.name = Kit.Text(r, 10)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

-- ligne « à désenchanter » : l'icône est un bouton sécurisé
local function makeDERow(parent)
    local r = makeRow(parent)
    r.icon:Hide()
    local b = CreateFrame("Button", nil, r, "SecureActionButtonTemplate")
    b:SetSize(ROW_H - 2, ROW_H - 2)
    b:SetPoint("LEFT", 1, 0)
    local useDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")
    b:RegisterForClicks(useDown and "LeftButtonDown" or "LeftButtonUp")
    -- 1.2.4 : plus de macro. Type « spell » + cible d'objet : le gabarit sécurisé du jeu n'utilise l'objet
    -- (target-bag / target-slot) QUE si le sort attend une cible d'objet. Si le sort échoue (GCD, autre
    -- action, déplacement), l'objet n'est donc jamais utilisé ni équipé.
    b:SetAttribute("type", "spell")
    -- vérification juste avant l'action (hors combat : la section est cachée en combat) :
    -- l'emplacement contient-il encore exactement cet objet ? Sinon, on n'agit pas.
    b:SetScript("PreClick", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        local e = r.entry
        local ok = e and C_Container.GetContainerItemLink(e.bag, e.slot) == e.link
        if ok then
            self:SetAttribute("spell", spellName())
            self:SetAttribute("target-bag", e.bag)
            self:SetAttribute("target-slot", e.slot)
        else
            self:SetAttribute("spell", nil)
            self:SetAttribute("target-bag", nil)
            self:SetAttribute("target-slot", nil)
            M:Refresh()
        end
    end)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local glow = b:CreateTexture(nil, "OVERLAY")
    glow:SetSize(12, 12)
    glow:SetPoint("BOTTOMRIGHT", 2, -2)
    glow:SetTexture("Interface\\Icons\\INV_Enchant_Disenchant")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.25)
    b:SetScript("OnEnter", function(self)
        local e = r.entry
        if not e then return end
        showBagTip(self, e)
        -- résultats possibles (déjà ajoutés par l'infobulle si Maj est enfoncée)
        if MP.AddDEOutcomes and not IsShiftKeyDown() then MP.AddDEOutcomes(GameTooltip, e.link) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Clic : désenchanter cet objet"], 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.secure = b
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", b, "RIGHT", 5, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    return r
end

local function build()
    local f = CreateFrame("Frame", "HammerAndDustMerchantFrame", UIParent)
    f:SetSize(W, 420)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:Hide()
    Kit.Window(f, 4)

    local title = Kit.Title(f.chrome, 12)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -3)
    title:SetText("Hammer & Dust")
    f.title = title

    local close = Kit.Close(f.chrome, 22)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 1, 4)
    close:SetScript("OnClick", function() M.closedByUser = true; f:Hide() end)

    -- section marchand
    local h1 = Kit.Text(f, 10, 1, 0.82, 0)
    h1:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -30)
    f.sellHead = h1

    local list = CreateFrame("Frame", nil, f)
    list:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -4)
    list:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        M.offset = math.max(0, (M.offset or 0) - delta * 2)
        M:Layout()
    end)
    f.sellList = list
    Kit.Panel(list)
    f.sellRows = {}

    local sellAll = Kit.Button(f, "", W - 2 * PAD, 21, "red")
    sellAll:SetScript("OnClick", function() M:SellAll() end)
    f.sellAll = sellAll

    local hint = Kit.Text(f, 10, Kit.C.mut[1], Kit.C.mut[2], Kit.C.mut[3])
    f.hint = hint
    local reset = Kit.Button(f, "", nil, 15)
    reset:SetScript("OnClick", function()
        M.showExcluded = not M.showExcluded
        M.offset = 0
        M:Layout()
    end)
    f.resetNever = reset

    -- section désenchantement : boutons sécurisés dans un cadre À PART (parent UIParent), sinon la fenêtre
    -- deviendrait protégée et ne pourrait plus se cacher en combat. Un pilote d'état le cache en combat.
    local deBox = CreateFrame("Frame", "HammerAndDustMerchantDE", UIParent, "SecureHandlerStateTemplate")
    deBox:SetFrameStrata("HIGH")
    deBox:SetFrameLevel(f:GetFrameLevel() + 10)
    deBox:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    deBox:SetSize(W, 10)
    deBox:Hide()
    f.deBox = deBox
    local h2 = Kit.Text(f, 10, Kit.C.dust[1], Kit.C.dust[2], Kit.C.dust[3])
    f.deHead = h2
    f.deRows = {}
    for i = 1, DE_ROWS do
        local r = makeDERow(deBox)
        r:SetScript("OnEnter", function(self)
            if not self.entry then return end
            showBagTip(self, self.entry)
            if MP.AddDEOutcomes and not IsShiftKeyDown() then
                MP.AddDEOutcomes(GameTooltip, self.entry.link)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnClick", function(self, button)
            if (button == "RightButton" or button == "MiddleButton") and self.entry then M:Exclude(self.entry) end
        end)
        f.deRows[i] = r
    end
    local deMore = Kit.Text(f, 10, Kit.C.mut[1], Kit.C.mut[2], Kit.C.mut[3])
    hooksecurefunc(f, "Hide", function() M:HideDE() end)
    f.deMore = deMore
    return f
end

------------------------------------------------------------------------
-- Remplissage
------------------------------------------------------------------------
local function moneyText(v) return MP.FormatMoney(v or 0, true) end

local function fillRow(r, e, valuePrefix)
    r.entry = e
    if r.icon:IsShown() then r.icon:SetTexture(e.icon) end
    if r.secure then r.secure.tex:SetTexture(e.icon) end
    local name = e.info.name or "?"
    local cnt = (e.count or 1) > 1 and ("|cffa0a0a0 x" .. e.count .. "|r") or ""
    r.name:SetText(qualityHex(e.quality) .. name .. "|r" .. cnt)
    local v = e.exclId and ("|cff60c0ff" .. L["remettre"] .. "|r") or moneyText(e.value)
    if e.cmp and e.cmp.approx and valuePrefix == "~" then v = "~" .. v end
    -- 1.4.9 : choix basé sur un prix HV peu fiable (raison dans l'infobulle) ; inutile pour les gris
    if e.cmp and e.cmp.unsure and not e.exclId and (e.quality or 0) > 0 then v = MP.DE.UNSURE .. v end
    r.value:SetText(v)
    r:Show()
end

function M:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local ench = knowsDisenchant()
    self.isEnchanter = ench
    self.rank = ench and enchantingRank() or nil
    self.sell, self.de, self.sellTotal = collect(ench)
    self:Layout()
end

function M:Layout()
    local f = self.frame
    if not f then return end
    local sell, de = self.sell or {}, self.de or {}
    local inCombat = InCombatLockdown and InCombatLockdown()

    local nNever = 0
    for _ in pairs(neverSell()) do nNever = nNever + 1 end
    if nNever == 0 then self.showExcluded = nil end
    local excl = self.showExcluded
    if excl then
        -- vue « Exclus » : objets jamais proposés, clic = les remettre
        sell = {}
        for id in pairs(neverSell()) do
            local info = MP.DE:ItemInfo(id) or { id = id, name = "#" .. id, quality = 1 }
            sell[#sell + 1] = { exclId = id, info = info, icon = info.icon or 134400, quality = info.quality }
        end
        table.sort(sell, function(a, b) return (a.info.name or "") < (b.info.name or "") end)
        f.sellHead:SetText(string.format(L["Exclus (%d) - clic : remettre :"], #sell))
    else
        f.sellHead:SetText(string.format(L["À vendre au marchand (%d) :"], #sell))
    end

    -- hauteur dispo : on garde la place de la section DE (enchanteurs) sous la liste
    local H = math.max(360, (MerchantFrame and MerchantFrame:GetHeight() or 420))
    f:SetHeight(H)
    local deBlock = (self.isEnchanter and #de > 0) and (22 + math.min(#de, DE_ROWS) * ROW_H + 16) or 0
    local fixed = PAD + 16 + 6 + 14 + 4 + 6 + 22 + 6 + 14 + PAD + deBlock
    local maxRows = math.max(3, floor((H - fixed) / ROW_H))
    local maxOff = math.max(0, #sell - maxRows)
    if (self.offset or 0) > maxOff then self.offset = maxOff end
    local off = self.offset or 0
    local shown = math.min(maxRows, #sell - off)
    f.sellList:SetHeight(math.max(1, maxRows * ROW_H))

    for i = 1, math.max(shown, #f.sellRows) do
        local r = f.sellRows[i]
        if not r and i <= shown then
            r = makeRow(f.sellList)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("RIGHT", f.sellList, "RIGHT", 0, 0)
            r:SetScript("OnEnter", function(self)
                local e = self.entry
                if not e then return end
                if e.exclId then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(e.exclId)
                    GameTooltip:Show()
                else
                    showBagTip(self, e)
                end
            end)
            r:SetScript("OnClick", function(self, button)
                local e = self.entry
                if not e then return end
                if e.exclId then
                    MP.SetExcluded(e.exclId, false)
                    MP:Print(L["%s : de nouveau proposé."], e.info.link or e.info.name or "?")
                    M:Refresh()
                elseif button == "RightButton" or button == "MiddleButton" then
                    M:Exclude(e)
                else
                    M:SellOne(e)
                end
            end)
            f.sellRows[i] = r
        end
        if r then
            if i <= shown then fillRow(r, sell[off + i]) else r:Hide(); r.entry = nil end
        end
    end

    -- bas de la liste : Tout vendre + aide
    local listBottomY = -(PAD + 16 + 6 + 14 + 4 + maxRows * ROW_H + 6)
    f.sellAll:ClearAllPoints()
    f.sellAll:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, listBottomY)
    f.sellAll:SetLabel(string.format(L["Tout vendre (%s)"], moneyText(self.sellTotal or 0)))
    f.sellAll:SetEnabled(#sell > 0 and not self.selling)
    f.sellAll:SetShown(not excl)
    f.hint:ClearAllPoints()
    f.hint:SetPoint("TOPLEFT", f.sellAll, "BOTTOMLEFT", 0, -4)
    local hint = excl and L["Clic : remettre dans la liste"] or L["Clic : vendre - clic droit / milieu : exclure"]
    if #sell > maxRows then hint = hint .. "  " .. L["(molette)"] end
    f.hint:SetText(hint)
    f.resetNever:SetShown(nNever > 0)
    f.resetNever:SetLabel(excl and L["Retour"] or string.format(L["Exclus (%d)"], nNever))
    f.resetNever:SetWidth(math.ceil(Kit.TextWidth(f.resetNever.label)) + 12)
    f.resetNever:ClearAllPoints()
    f.resetNever:SetPoint("TOPRIGHT", f.sellAll, "BOTTOMRIGHT", 0, -2)

    -- section DE (boutons sécurisés : jamais modifiés en combat)
    local showDE = self.isEnchanter and #de > 0
    f.deHead:SetShown(showDE)
    f.deMore:SetShown(showDE and #de > DE_ROWS)
    if inCombat then
        self.dirty = true
        return
    end
    if showDE then
        f.deHead:ClearAllPoints()
        -- 1.2.3 : positions calculées depuis la fenêtre (un cadre protégé ne peut pas s'ancrer à un texte)
        local deTop = listBottomY - 22 - 4 - 12 - 10
        f.deHead:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, deTop)
        f.deHead:SetText(string.format(L["À désenchanter (%d) - clic sur l'icône :"], #de))
        f.deBox:ClearAllPoints()
        f.deBox:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, deTop - 14 - 4)
        f.deBox:SetSize(W - 2 * PAD, math.min(#de, DE_ROWS) * ROW_H)
        if not self.deDriver then
            RegisterStateDriver(f.deBox, "visibility", "[combat] hide; show")
            self.deDriver = true
        end
    else
        self:HideDE()
    end
    local spell = spellName()
    for i = 1, DE_ROWS do
        local r = f.deRows[i]
        local e = showDE and de[i] or nil
        if e then
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", f.deBox, "TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("RIGHT", f.deBox, "RIGHT", 0, 0)
            r.secure:SetAttribute("spell", spell)
            r.secure:SetAttribute("target-bag", e.bag)
            r.secure:SetAttribute("target-slot", e.slot)
            fillRow(r, e, "~")
            local need = requiredSkill(e.info.ilvl)
            if self.rank and self.rank < need then
                r.value:SetText("|cffff6060" .. string.format(L["comp. %d"], need) .. "|r")
            end
        else
            r:Hide()
            r.entry = nil
            r.secure:SetAttribute("spell", nil)
            r.secure:SetAttribute("target-bag", nil)
            r.secure:SetAttribute("target-slot", nil)
        end
    end
    if showDE and #de > DE_ROWS then
        f.deMore:ClearAllPoints()
        f.deMore:SetPoint("TOPLEFT", f.deRows[DE_ROWS], "BOTTOMLEFT", 0, -2)
        f.deMore:SetText(string.format(L["+ %d autres (dans l'onglet Sacs)"], #de - DE_ROWS))
    end
    self.dirty = nil
end

-- ne plus jamais proposer cet objet (vente ni désenchantement) ; réversible via « Exclus »
function M:Exclude(e)
    if not (e and e.info and e.info.id) then return end
    MP.SetExcluded(e.info.id, true)
    MP:Print(L["%s : ne sera plus proposé (bouton Exclus pour le remettre)."], e.link or e.info.name or "?")
    self:Refresh()
end

-- cache la section DE (hors combat seulement ; en combat le pilote d'état l'a déjà cachée)
function M:HideDE()
    local f = self.frame
    if not (f and f.deBox) then return end
    if InCombatLockdown and InCombatLockdown() then
        self.hideDEAfterCombat = true
        return
    end
    if self.deDriver then
        UnregisterStateDriver(f.deBox, "visibility")
        self.deDriver = nil
    end
    f.deBox:Hide()
    self.hideDEAfterCombat = nil
end

------------------------------------------------------------------------
-- Vente
------------------------------------------------------------------------
local function stillThere(e)
    local link = C_Container.GetContainerItemLink(e.bag, e.slot)
    return link == e.link
end

function M:SellOne(e)
    if not (MerchantFrame and MerchantFrame:IsShown()) then return end
    if not stillThere(e) then self:Refresh(); return end
    C_Container.UseContainerItem(e.bag, e.slot)
end

function M:SellAll()
    if self.selling or not self.sell or #self.sell == 0 then return end
    local queue = {}
    for i = 1, #self.sell do queue[i] = self.sell[i] end
    self.selling = true
    self.frame.sellAll:SetEnabled(false)
    local i = 0
    local function step()
        i = i + 1
        local e = queue[i]
        if not e or not (MerchantFrame and MerchantFrame:IsShown()) then
            M.selling = nil
            M:Refresh()
            return
        end
        if stillThere(e) then C_Container.UseContainerItem(e.bag, e.slot) end
        C_Timer.After(SELL_DELAY, step)
    end
    step()
end

------------------------------------------------------------------------
-- Événements
------------------------------------------------------------------------
local pending
local function refreshSoon()
    if pending or not (M.frame and M.frame:IsShown()) then return end
    pending = true
    C_Timer.After(0.25, function()
        pending = nil
        if not M.selling then M:Refresh() end
    end)
end

local function onShow()
    if not (MP.settings and MP.settings.merchantWindow) then return end
    if not MerchantFrame then return end
    M.frame = M.frame or build()
    M.closedByUser = nil
    M.offset = 0
    local f = M.frame
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)
    f:Show()
    M:Refresh()
end

local function onClosed()
    M.selling = nil
    if M.frame then M.frame:Hide() end
end

MP:On("READY", function()
    MP:RegisterEvent("MERCHANT_SHOW", onShow)
    MP:RegisterEvent("MERCHANT_CLOSED", onClosed)
    MP:RegisterEvent("BAG_UPDATE_DELAYED", refreshSoon)
    MP:On("EXCLUDE_CHANGED", function() if M.frame and M.frame:IsShown() then M:Refresh() end end)
    MP:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if M.hideDEAfterCombat and not (M.frame and M.frame:IsShown()) then M:HideDE() end
        if M.dirty and M.frame and M.frame:IsShown() then M:Layout() end
    end)
end)
