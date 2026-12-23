-- Hammer & Dust : onglet « Sacs » en trois piles et matériaux d'un objet (v1.5.1).
-- MP.DEPanel:CreateBagList(parent) -> list (list.frame, list:Refresh())
--   phrase de total + tri, puis trois piles : Désenchanter / Vendre à l'HV / Marchand.
-- MP.DEPanel:CreateMaterials(parent) -> m (m.frame, m:SetItem(objet), m:Rerender(), m.onResize, m.height)
--   une ligne de 16 px par matériau ; m.height = 0 si rien à montrer.
local ADDON, MP = ...
local L = MP.L
local Kit = MP.UIKit
local C = Kit.C

local Panel = {}
MP.DEPanel = Panel

local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

local ORANGE = "|cffffb05c"

------------------------------------------------------------------------
-- Petits outils
------------------------------------------------------------------------
local function Text(parent, size, c, justify)
    local fs = Kit.Text(parent, size, c[1], c[2], c[3])
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

-- largeur du texte entier, même si la zone de texte est trop étroite pour lui
local textWidth = Kit.TextWidth

-- réduit la police jusqu'à ce que le texte tienne
local function fit(fs, font, size, minSize, width)
    local s = size
    fs:SetFont(font, s, "")
    while s > minSize and textWidth(fs) > width do
        s = s - 1
        fs:SetFont(font, s, "")
    end
end

local qualityRGB = Kit.Quality

------------------------------------------------------------------------
-- Objets à redessiner quand les infos d'objet arrivent / les données changent
------------------------------------------------------------------------
local waiting = setmetatable({}, { __mode = "k" })   -- [obj] = true : attend GET_ITEM_INFO_RECEIVED
local mats = setmetatable({}, { __mode = "k" })
local lists = setmetatable({}, { __mode = "k" })
local flushQueued = false

local function flushWaiting()
    flushQueued = false
    local copy = {}
    for obj in pairs(waiting) do copy[#copy + 1] = obj end
    wipe(waiting)
    for i = 1, #copy do
        local obj = copy[i]
        obj.retries = (obj.retries or 0) + 1
        if obj.frame:IsVisible() then obj:Rerender() else obj.dirty = true end
    end
end

local function queueFlush()
    if flushQueued or not next(waiting) then return end
    flushQueued = true
    C_Timer.After(0.3, flushWaiting)
end

-- attendre GET_ITEM_INFO_RECEIVED (5 essais au plus : un objet inconnu ne boucle pas)
local function wait(obj)
    if (obj.retries or 0) < 5 then waiting[obj] = true end
end

local function rerenderAll()
    for m in pairs(mats) do
        if m.frame:IsVisible() then m:Rerender() else m.dirty = true end
    end
    for list in pairs(lists) do
        if list.frame:IsVisible() then list:Refresh() else list.dirty = true end
    end
end

local bagQueued = false
local function onBagUpdate()
    if bagQueued then return end
    local any = false
    for list in pairs(lists) do
        if list.frame:IsVisible() then any = true else list.dirty = true end
    end
    if not any then return end
    bagQueued = true
    C_Timer.After(0.5, function()
        bagQueued = false
        for list in pairs(lists) do
            if list.frame:IsVisible() then list:Refresh() else list.dirty = true end
        end
    end)
end

MP:On("READY", function()
    MP:RegisterEvent("GET_ITEM_INFO_RECEIVED", queueFlush)
    MP:RegisterEvent("BAG_UPDATE_DELAYED", onBagUpdate)
    MP:On("DB_UPDATED", rerenderAll)
    MP:On("DE_SAMPLE", rerenderAll)
    -- exclusion changée (ici ou chez le marchand) : simple re-rendu, pas de relecture des sacs
    MP:On("EXCLUDE_CHANGED", function()
        for list in pairs(lists) do
            if list.frame:IsVisible() then list:Render() else list.dirty = true end
        end
    end)
end)

------------------------------------------------------------------------
-- Matériaux d'un objet : une ligne par résultat possible du désenchantement
------------------------------------------------------------------------
local MAT_H = 16
local MAX_MATS = 6
local QTY_W, PRICE_W = 80, 52           -- largeurs de la maquette ; élargies si un texte dépasse

local Mats = {}
Mats.__index = Mats

local function qtyText(o)
    local q
    if o.minQ ~= o.maxQ then
        q = string.format(o.maxQ - o.minQ == 1 and L["%s ou %s"] or L["%s à %s"], o.minQ, o.maxQ)
    elseif o.meanQ ~= o.minQ then
        q = string.format("%.1f", o.meanQ)
    else
        q = tostring(o.minQ)
    end
    local pct = o.chance * 100
    local ptxt = (pct < 1 and pct > 0) and string.format("%.1f", pct) or tostring(floor(pct + 0.5))
    return string.format(L["%s, à %s %%"], q, ptxt)
end

local function matOnEnter(r)
    if not r.id then return end
    local DE = MP.DE
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. r.id)
    GameTooltip:AddLine(" ")
    local src
    if r.source == "observed" then
        src = string.format(L["Chances : observé sur %d DE"], r.n or 0)
    else
        src = L["Chances : table du jeu"]
        if r.n and r.n > 0 then src = src .. string.format(L[" (%d DE notés)"], r.n) end
    end
    GameTooltip:AddLine(src, C.mut[1], C.mut[2], C.mut[3])
    local price, level, age = DE:MatPrice(r.id)
    if price then
        GameTooltip:AddLine(L["Prix HV"] .. " : |cff" .. DE:FreshColor(level) .. (DE:FreshText(level, age)) .. "|r",
            C.mut[1], C.mut[2], C.mut[3])
    else
        GameTooltip:AddLine(ORANGE .. L["prix manquant"] .. "|r")
    end
    GameTooltip:Show()
end

function Panel:CreateMaterials(parent)
    local m = setmetatable({ rows = {}, shown = 0, height = 0 }, Mats)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(max((parent and parent:GetWidth()) or 0, 200), 0.001)
    m.frame = f
    f:SetScript("OnShow", function()
        if m.dirty then m:Rerender() end
    end)
    f:SetScript("OnSizeChanged", function() m:LayoutRows() end)
    mats[m] = true
    return m
end

function Mats:NewRow(i)
    local r = CreateFrame("Frame", nil, self.frame)
    r:SetHeight(MAT_H)
    r:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, -(i - 1) * MAT_H)
    r:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", 0, -(i - 1) * MAT_H)
    r:EnableMouse(true)
    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:SetBlendMode("ADD")
    if not Kit.AtlasCrop(r.hl, "auctionhouse-ui-row-highlight", 0, 1, 0, 1) then r.hl:SetColorTexture(0.1, 0.2, 0.6, 0.3) end
    r.hl:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(13, 13)
    r.icon:SetPoint("LEFT", r, "LEFT", 1, 0)
    r.icon:SetTexCoord(Kit.CROP, 1 - Kit.CROP, Kit.CROP, 1 - Kit.CROP)
    r.name = Text(r, 10, C.mut)
    r.name:SetPoint("LEFT", r, "LEFT", 20, 0)
    r.price = Text(r, 10, C.ink, "RIGHT")
    r.price:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.qty = Text(r, 10, C.mut)
    r:SetScript("OnEnter", function(row) row.hl:Show(); matOnEnter(row) end)
    r:SetScript("OnLeave", function(row) row.hl:Hide(); GameTooltip_Hide() end)
    self.rows[i] = r
    return r
end

-- colonnes alignées : icône, nom (le reste), quantité et chance, prix
function Mats:LayoutRows()
    local w = self.frame:GetWidth() or 0
    if w < 40 or self.shown == 0 then return end
    local qw, pw = QTY_W, PRICE_W
    for i = 1, self.shown do
        qw = max(qw, ceil(textWidth(self.rows[i].qty)) + 6)
        pw = max(pw, ceil(textWidth(self.rows[i].price)))
    end
    for i = 1, self.shown do
        local r = self.rows[i]
        r.qty:ClearAllPoints()
        r.qty:SetPoint("LEFT", r, "RIGHT", -(pw + qw), 0)
        r.name:SetWidth(max(20, w - 20 - 6 - qw - pw))
    end
end

-- même objet : on garde le compteur d'essais (sinon un objet qui ne charge jamais boucle)
function Mats:SetItem(item)
    if item ~= self.item then self.retries = 0 end
    self.item = item
    self:Rerender()
end

function Mats:Rerender()
    self.dirty = false
    local DE = MP.DE
    local list, source, n, _
    local pending = false
    if self.item then
        if DE:ItemInfo(self.item) then
            _, _, list, source, n = DE:GetValue(self.item)
        else
            pending = true
        end
    end
    local count = list and min(#list, MAX_MATS) or 0
    for i = 1, count do
        local o = list[i]
        local r = self.rows[i] or self:NewRow(i)
        r.id, r.source, r.n = o.id, source, n
        local mi = DE:ItemInfo(o.id)
        if mi then
            r.icon:SetTexture(mi.icon)
            r.name:SetText(mi.name)
            r.name:SetTextColor(qualityRGB(mi.quality))
        else
            pending = true
            r.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            r.name:SetText(L["Chargement..."])
            r.name:SetTextColor(C.mut[1], C.mut[2], C.mut[3])
        end
        r.qty:SetText(qtyText(o))
        local price = DE:MatPrice(o.id)
        r.price:SetText(price and MP.FormatMoney(price, true) or (ORANGE .. "?|r"))
        r:Show()
        if GameTooltip:IsOwned(r) then matOnEnter(r) end
    end
    for i = count + 1, #self.rows do
        self.rows[i].id = nil
        self.rows[i]:Hide()
    end
    self.shown = count
    self:LayoutRows()
    if pending then wait(self) end

    -- le cadre reste affiché même vide (caché, il ne serait plus réveillé) ; 0.001 : une hauteur nulle
    -- rendrait sa position invalide pour ce qui s'y ancre
    local h = count * MAT_H
    if h ~= self.height then
        self.height = h
        self.frame:SetHeight(h > 0 and h or 0.001)
        if self.onResize then self.onResize(self, h) end
    end
end

------------------------------------------------------------------------
-- Onglet « Sacs » : trois piles
------------------------------------------------------------------------
local TOP_H, TOP_GAP = 20, 5
local GAP = 5                           -- entre deux piles
local HEAD_H = 24
local CELL_H = 30
local CELL_X = 32                       -- début du texte d'une case
local PAD_X, PAD_TOP, COL_GAP = 5, 5, 4
local DUST_H = 58
local MIN_COL = 130                     -- en dessous : une seule colonne
local PILES = { "de", "ah", "vendor" }

local List = {}
List.__index = List

-- clés françaises : traduites à l'affichage (la langue choisie n'est connue qu'au READY)
local SORTS = {
    { key = "value", label = "Valeur" },
    { key = "gain", label = "Gain" },
    { key = "name", label = "Nom" },
}
local EMPTY = {
    de = "Rien à désenchanter : tes objets valent plus vendus entiers.",
    ah = "Rien à mettre en vente : l'HV ne paie pas mieux.",
    vendor = "Rien pour le marchand : tes objets valent plus ailleurs.",
}

-- pire fraîcheur parmi les prix comparés (HV, DE) -> niveau, âge
local function worstLevel(cmp)
    local rank = MP.DE.LEVEL_RANK
    local lv, age
    if cmp.ahNet then lv, age = cmp.ahLevel, cmp.ahAge end
    if cmp.de and cmp.deLevel then
        local r1, r2 = lv and rank[lv] or 0, rank[cmp.deLevel] or 0
        if r2 > r1 or (r2 == r1 and (cmp.deAge or 0) > (age or 0)) then lv, age = cmp.deLevel, cmp.deAge end
    end
    return lv, age
end

local function freshColored(level, age)
    local DE = MP.DE
    return "|cff" .. DE:FreshColor(level) .. (DE:FreshText(level, age)) .. "|r"
end

-- les trois valeurs et leur fraîcheur
local function addValues(e)
    local DE, cmp = MP.DE, e.cmp
    local st = MP.settings or {}
    local r, g, b = C.mut[1], C.mut[2], C.mut[3]
    if st.tooltipDE and st.tipCompare and (cmp.ahNet or cmp.de) then
        -- Tooltip.lua vient d'écrire les trois valeurs et les avertissements : il ne manque que les dates
        local parts = {}
        if cmp.ahNet then parts[#parts + 1] = L["HV"] .. " : " .. freshColored(cmp.ahLevel, cmp.ahAge) end
        if cmp.de then parts[#parts + 1] = L["Matériaux"] .. " : " .. freshColored(cmp.deLevel, cmp.deAge) end
        GameTooltip:AddLine(table.concat(parts, "  -  "), r, g, b)
    else
        local function line(key, text, level, age)
            if level then text = text .. "  (" .. freshColored(level, age) .. ")" end
            GameTooltip:AddDoubleLine(L[DE.CHOICE[key].label], text, r, g, b, 1, 1, 1)
        end
        line("vendor", cmp.vendor and MP.FormatMoney(cmp.vendor, true) or L["invendable"])
        if cmp.ahNet then
            line("ah", (cmp.unsure and DE.UNSURE or "") .. MP.FormatMoney(cmp.ahNet, true), cmp.ahLevel, cmp.ahAge)
        else
            line("ah", cmp.bound and L["lié"] or L["pas de prix"])
        end
        if cmp.de then
            line("de", (cmp.approx and "~" or "") .. MP.FormatMoney(cmp.de, true), cmp.deLevel, cmp.deAge)
        else
            line("de", cmp.deMissing and (ORANGE .. L["prix manquant"] .. "|r") or L["non désenchantable"])
        end
    end
    if not (st.tooltipDE and st.tipWarn) then
        local notes = DE:Notices(cmp)
        for i = 1, #notes do
            GameTooltip:AddLine("|cff" .. DE:FreshColor(notes[i][2]) .. notes[i][1] .. "|r")
        end
    end
    if cmp.smallGap then GameTooltip:AddLine(L["Écart trop faible : le marchand, c'est immédiat."], r, g, b) end
end

local function cellOnEnter(r)
    local e = r.entry
    if not e then return end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    if GameTooltip.SetBagItem then
        GameTooltip:SetBagItem(e.bag, e.slot)
    else
        GameTooltip:SetHyperlink(e.link)
    end
    GameTooltip:AddLine(" ")
    addValues(e)
    if MP.IsExcluded(e.id) then GameTooltip:AddLine(L["Exclu : jamais proposé à la vente."], 1, 0.5, 0.3) end
    GameTooltip:AddLine(L["Clic : mettre en vente à l'HV - clic droit : fiche et graphique"], 0.6, 0.8, 1)
    GameTooltip:AddLine(L["Clic du milieu : exclure / remettre - Maj-clic : lien dans le chat"], 0.6, 0.8, 1)
    GameTooltip:Show()
end

-- 1.4.0 : clic gauche = mettre en vente (HV ouvert), clic droit = fiche de l'objet (graphique, tendances)
local function cellOnClick(r, button)
    local e = r.entry
    if not e then return end
    -- Maj-clic : lien dans le chat, comme partout dans le jeu
    if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink and ChatEdit_InsertLink(e.link) then
        return
    end
    -- 1.4.1 : clic du milieu = exclure / réintégrer (même liste que la fenêtre du marchand)
    if button == "MiddleButton" then
        local on = not MP.IsExcluded(e.id)
        MP.SetExcluded(e.id, on)
        if on then
            MP:Print(L["%s : exclu (plus proposé à la vente). Clic du milieu pour le remettre."], e.link or e.name or "?")
        else
            MP:Print(L["%s : de nouveau proposé."], e.link or e.name or "?")
        end
        return
    end
    if button == "RightButton" then
        if MP.UI and MP.UI.ShowItem then MP.UI:ShowItem(e.link or e.id, e.bound) end
    elseif MP.IsExcluded(e.id) then
        MP:Print(L["%s est exclu : clic du milieu pour le remettre avant de le vendre."], e.link or e.name or "?")
    elseif MP.Post and MP.Post.Open then
        MP.Post:Open(e)
    end
end

-- valeur ou gain : le plus grand d'abord ; nom : A -> Z ; départage par le sac, pour un ordre stable
local function sortEntries(entries, key)
    table.sort(entries, function(a, b)
        if key == "gain" then
            local ga, gb = a.gain or 0, b.gain or 0
            if ga ~= gb then return ga > gb end
        end
        if key ~= "name" then
            local va, vb = a.bestValue or 0, b.bestValue or 0
            if va ~= vb then return va > vb end
        end
        local na, nb = a.name or "", b.name or ""
        if na ~= nb then return na < nb end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
end

------------------------------------------------------------------------
-- Case d'un objet
------------------------------------------------------------------------
local function newCell(pile, i)
    local r = CreateFrame("Button", nil, pile.body)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    r:SetFrameLevel(pile.body:GetFrameLevel() + 3)          -- devant le tas de poussière
    r.icon = Kit.Icon(r, 22)
    r.icon:SetPoint("LEFT", r, "LEFT", 5, 0)
    r.name = Text(r, 12, C.ink)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", CELL_X, -3)
    r.count = Text(r, 10, C.mut)
    r.count:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
    r.value = Text(r, 12, C.ink)
    r.value:SetPoint("TOPLEFT", r, "TOPLEFT", CELL_X, -17)
    r.gain = Text(r, 12, C.ok)
    r.gain:SetPoint("LEFT", r.value, "RIGHT", 6, 0)
    r.tag = Text(r, 10, C.mut, "RIGHT")
    r.tag:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, -17)
    r:SetScript("OnEnter", cellOnEnter)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", cellOnClick)
    Kit.RowLights(r)
    r.stripe = Kit.Stripe(r)
    pile.cells[i] = r
    return r
end

-- remarques de la ligne 2, de la plus complète à la plus courte : la première qui tient est affichée
-- (tout est de toute façon en clair dans l'infobulle)
local function tagVariants(e)
    local DE, cmp = MP.DE, e.cmp
    local miss, missShort
    if e.deMissing then
        miss, missShort = ORANGE .. L["DE sans prix"] .. "|r", ORANGE .. L["DE ?"] .. "|r"
    elseif cmp.noData and MP.settings and MP.settings.warnNoData then
        miss, missShort = ORANGE .. L["HV sans prix"] .. "|r", ORANGE .. L["HV ?"] .. "|r"
    end
    local age, ageShort
    if e.level and e.level ~= "fresh" then
        age = freshColored(e.level, e.age)
        ageShort = "|cff" .. DE:FreshColor(e.level)
            .. (e.age and string.format(L["%d j"], e.age) or L["âge ?"]) .. "|r"
    end
    if miss and age then
        return { miss .. "  " .. age, missShort .. "  " .. age, missShort .. "  " .. ageShort, missShort }
    end
    if miss then return { miss, missShort } end
    if age then return { age, ageShort } end
    return {}
end

local function setCell(r, e, w)
    local DE = MP.DE
    local excl = MP.IsExcluded(e.id)
    local avail = w - CELL_X - 5
    r.entry = e
    r:SetAlpha(excl and 0.55 or 1)
    r.icon:SetItem(e.icon, e.quality)

    -- la pile (« x3 ») reste lisible : c'est le nom qui est coupé
    r.count:SetText(e.count and e.count > 1 and ("x" .. e.count) or "")
    local cw = textWidth(r.count)
    r.name:SetWidth(0)
    r.name:SetText(e.name or "?")
    if excl then r.name:SetTextColor(0.6, 0.6, 0.6) else r.name:SetTextColor(qualityRGB(e.quality)) end
    r.name:SetWidth(max(20, min(ceil(textWidth(r.name)) + 1, avail - (cw > 0 and cw + 4 or 0))))

    local prefix = (e.best == "de" and e.approx and "~") or (e.best == "ah" and e.unsure and DE.UNSURE) or ""
    r.value:SetText(prefix .. MP.FormatMoney(e.bestValue, true))
    fit(r.value, Kit.FONT, 12, 8, avail)
    local used = textWidth(r.value)

    r.gain:SetText("")
    if excl then
        r.gain:SetText(ORANGE .. L["exclu"] .. "|r")
    elseif e.gain and e.gain >= 1 then
        r.gain:SetText("+" .. MP.FormatMoney(e.gain, true))
    end
    local gw = textWidth(r.gain)
    if gw > 0 and used + 6 + gw <= avail then
        used = used + 6 + gw
    else
        r.gain:SetText("")
    end

    local tags = tagVariants(e)
    local ok = false
    for i = 1, #tags do
        r.tag:SetText(tags[i])
        if used + 8 + textWidth(r.tag) <= avail then ok = true; break end
    end
    if not ok then r.tag:SetText("") end
    r:Show()
    if GameTooltip:IsOwned(r) then cellOnEnter(r) end       -- défilement ou exclusion sous la souris
end

------------------------------------------------------------------------
-- Pile
------------------------------------------------------------------------
local function newPile(list, key)
    local ch, DE = Kit.CHOICE[key], MP.DE
    local p = { key = key, cells = {}, offset = 0, items = {}, cols = 1, vis = 1, colW = 100 }
    local f = CreateFrame("Frame", nil, list.frame)
    p.frame = f

    -- en-tête : la case des colonnes du jeu, l'icône du choix et un fin liseré de sa couleur
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", 2, 0)
    head:SetPoint("TOPRIGHT", -2, 0)
    head:SetHeight(HEAD_H)
    Kit.HeaderCell(head)
    local c = ch.color
    local rule = head:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT", 4, 0)
    rule:SetPoint("BOTTOMRIGHT", -4, 0)
    rule:SetHeight(1)
    Kit.Fill(rule, c, 0.8)
    local ic = Kit.Icon(head, 16)
    ic:SetPoint("LEFT", head, "LEFT", 8, 0)
    ic:SetItem(ch.icon, 1)
    p.title = Kit.Title(head, 12, c)
    p.title:SetPoint("LEFT", head, "LEFT", 30, 0)
    p.title:SetText(L[key == "vendor" and DE.CHOICE.vendor.label or DE.CHOICE[key].verb])
    p.total = Text(head, 12, C.ink, "RIGHT")
    p.total:SetPoint("RIGHT", head, "RIGHT", -10, 0)

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -HEAD_H)
    body:SetPoint("BOTTOMRIGHT")
    Kit.Panel(body, true, key == "de" and "categories" or key == "vendor" and "sell-right" or "index")
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        local off = max(0, min(p.offset - delta * 2, p.maxOff or 0))
        if off ~= p.offset then
            p.offset = off
            list:RenderPile(p)
        end
    end)
    p.body = body
    local over = CreateFrame("Frame", nil, f)               -- la bordure passe devant le tas et les cases
    over:SetAllPoints(body)
    over:SetFrameLevel(f:GetFrameLevel() + 12)
    Kit.Panel(over, "edge")

    if key == "de" then
        p.dust = Kit.Dust(body)
        p.dust.frame:SetFrameLevel(body:GetFrameLevel() + 1)
        p.dust.frame:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
        p.dust:Hide()
    end

    -- indicateur de défilement, devant les cases
    local bar = CreateFrame("Frame", nil, body)
    bar:SetFrameLevel(body:GetFrameLevel() + 5)
    bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", -3, -PAD_TOP)
    bar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -3, 4)
    bar:SetWidth(6)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    if not Kit.AtlasCrop(track, "!minimal-scrollbar-small-track-middle", 0, 1, 0, 1) then track:SetColorTexture(1, 1, 1, 0.08) end
    p.thumb = bar:CreateTexture(nil, "ARTWORK")
    p.thumb:SetWidth(6)
    if not Kit.AtlasCrop(p.thumb, "minimal-scrollbar-small-thumb-middle", 0, 1, 0.1, 0.16) then Kit.Fill(p.thumb, { 0.4, 0.4, 0.4 }) end
    if p.thumb.SetDesaturated then p.thumb:SetDesaturated(true) end
    bar:Hide()
    p.bar = bar

    p.empty = Text(body, 11, C.mut, "CENTER")
    p.empty:SetWordWrap(true)
    p.empty:SetPoint("TOPLEFT", body, "TOPLEFT", 14, -40)
    p.empty:SetPoint("TOPRIGHT", body, "TOPRIGHT", -14, -40)
    return p
end

function List:RenderPile(p)
    local items, cols = p.items, p.cols
    local rows = ceil(#items / cols)
    p.maxOff = max(0, rows - p.vis)
    p.offset = max(0, min(p.offset, p.maxOff))
    local first = p.offset * cols
    local n = min(p.vis * cols, #items - first)
    for i = 1, n do
        local r = p.cells[i] or newCell(p, i)
        local col, row = (i - 1) % cols, floor((i - 1) / cols)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", p.body, "TOPLEFT", PAD_X + col * (p.colW + COL_GAP), -(PAD_TOP + row * CELL_H))
        r:SetSize(p.colW, CELL_H)
        setCell(r, items[first + i], p.colW)
        r.stripe(p.offset + row + 1)
    end
    for i = n + 1, #p.cells do
        p.cells[i].entry = nil
        p.cells[i]:Hide()
    end

    if p.maxOff > 0 then
        local th = max(1, (p.body:GetHeight() or 0) - PAD_TOP - 4)
        local size = max(12, th * p.vis / rows)
        p.thumb:ClearAllPoints()
        p.thumb:SetPoint("TOPRIGHT", p.bar, "TOPRIGHT", 0, -(th - size) * (p.offset / p.maxOff))
        p.thumb:SetHeight(size)
        p.bar:Show()
    else
        p.bar:Hide()
    end
    if p.dust then
        if #items > 0 and (p.w or 0) > 0 then p.dust:Layout(p.w, DUST_H) else p.dust:Hide() end
    end
end

------------------------------------------------------------------------
-- Liste
------------------------------------------------------------------------
function Panel:CreateBagList(parent)
    local list = setmetatable({ entries = {}, piles = {}, sortBtns = {}, sortKey = "value" }, List)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    list.frame = f

    -- « Tes sacs valent X si tu suis ces trois piles. » : le prix a la police des chiffres, d'où trois textes
    list.before = Kit.Title(f, 14)
    list.before:SetPoint("LEFT", f, "TOPLEFT", 4, -TOP_H / 2)
    list.price = Text(f, 14, C.ink)
    list.after = Kit.Title(f, 14)

    for i = 1, #SORTS do
        local s = SORTS[i]
        local b = Kit.Link(f, L[s.label], 18)
        b:SetScript("OnClick", function() list:SetSort(s.key) end)
        list.sortBtns[i] = b
    end
    -- bouton « Exclus (N) » / « Retour » : n'affiche QUE les exclus (clic du milieu = remettre)
    list.exclBtn = Kit.Button(f, "", 60, 19)
    list.exclBtn:SetScript("OnClick", function()
        list.showExcluded = not list.showExcluded
        list:ResetScroll()
        list:Render()
    end)
    -- actualiser : le bouton doré du jeu, en haut à droite comme dans ses onglets
    list.refreshBtn = Kit.Refresh(f)
    list.refreshBtn:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 12)
    list.refreshBtn:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Actualiser"], 1, 1, 1)
        GameTooltip:Show()
    end)
    list.refreshBtn:HookScript("OnLeave", GameTooltip_Hide)
    list.refreshBtn:SetScript("OnClick", function() list:Refresh() end)

    for i = 1, #PILES do list.piles[i] = newPile(list, PILES[i]) end

    f:SetScript("OnSizeChanged", function() list:Layout() end)
    f:SetScript("OnShow", function()
        if list.dirty then list:Refresh() end
    end)
    lists[list] = true
    list.dirty = true
    return list
end

function List:ResetScroll()
    for i = 1, #self.piles do self.piles[i].offset = 0 end
end

function List:SetSort(key)
    if self.sortKey == key then return end
    self.sortKey = key
    sortEntries(self.entries, key)
    self:ResetScroll()
    self:Render()
end

-- trois piles : celle de l'HV tient deux colonnes
function List:Layout()
    local w, h = self.frame:GetWidth() or 0, self.frame:GetHeight() or 0
    if w < 100 or h < 100 then return end
    local deW, vendorW = floor(w * 0.25), floor(w * 0.27)
    local widths = { deW, floor(w) - deW - vendorW - 2 * GAP, vendorW }
    local pileH = max(HEAD_H + PAD_TOP + CELL_H, h - TOP_H - TOP_GAP)
    local x = 0
    for i = 1, #self.piles do
        local p, pw = self.piles[i], max(60, widths[i])
        p.w = pw
        p.frame:ClearAllPoints()
        p.frame:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -(TOP_H + TOP_GAP))
        p.frame:SetSize(pw, pileH)
        x = x + pw + GAP
        local inner = pw - 2 * PAD_X
        p.cols = (p.key == "ah" and (inner - COL_GAP) / 2 >= MIN_COL) and 2 or 1
        p.colW = floor((inner - (p.cols - 1) * COL_GAP) / p.cols)
        p.vis = max(1, floor((pileH - HEAD_H - PAD_TOP) / CELL_H))
    end
    self:Render()
end

-- boutons à droite (celui des exclus ne laisse pas de trou quand il est caché), phrase à gauche
function List:LayoutTop(sum)
    local x = 0
    local function place(b, gap)
        local bw = ceil(textWidth(b.label)) + 16
        b:SetWidth(bw)
        b:ClearAllPoints()
        b:SetPoint("RIGHT", self.frame, "TOPRIGHT", -x, -TOP_H / 2)
        x = x + bw + gap
    end
    if self.exclBtn:IsShown() then place(self.exclBtn, 6) end
    x = x + 6
    for i = #self.sortBtns, 1, -1 do place(self.sortBtns[i], 2) end

    local before, price, after = self.message, "", ""
    if not before then
        local s = L["Tes sacs valent %s si tu suis ces trois piles."]
        local a, b = s:find("%s", 1, true)
        before, price, after = strtrim(s:sub(1, a - 1)), MP.FormatMoney(sum, true), strtrim(s:sub(b + 1))
    end
    self.before:SetWidth(0)
    self.after:SetWidth(0)
    self.before:SetText(before)
    self.price:SetText(price)
    self.after:SetText(after)
    local avail = max(40, (self.frame:GetWidth() or 0) - x - 14)
    local font, size = Kit.TitleFont(), 14
    local wb, wp, wa, space
    while true do
        self.before:SetFont(font, size, "")
        self.price:SetFont(Kit.FONT, size, "")
        self.after:SetFont(font, size, "")
        space = price ~= "" and ceil(size * 0.3) or 0
        wb, wp, wa = ceil(textWidth(self.before)) + 1, ceil(textWidth(self.price)), ceil(textWidth(self.after)) + 1
        if size <= 10 or wb + wp + wa + 2 * space <= avail then break end
        size = size - 1
    end
    wb = min(wb, avail)
    self.before:SetWidth(wb)
    self.price:ClearAllPoints()
    self.price:SetPoint("LEFT", self.frame, "TOPLEFT", 4 + wb + space, -TOP_H / 2)
    self.after:ClearAllPoints()
    self.after:SetPoint("LEFT", self.frame, "TOPLEFT", 4 + wb + wp + 2 * space, -TOP_H / 2)
    local left = avail - wb - wp - 2 * space
    self.after:SetWidth(max(1, min(wa, left)))
    self.after:SetShown(price ~= "" and left > 20)
end

-- répartit les objets entre les piles et redessine tout (sans relire les sacs)
function List:Render()
    if not self.piles[1].w then return end          -- pas encore de taille : Layout s'en chargera
    local all, nEx, sum = self.entries, 0, 0
    for i = 1, #all do
        if MP.IsExcluded(all[i].id) then nEx = nEx + 1 end
    end
    if nEx == 0 then self.showExcluded = nil end
    local showEx = self.showExcluded and true or false
    local by = { de = {}, ah = {}, vendor = {} }
    local totals = { de = 0, ah = 0, vendor = 0 }
    local shown, noMat, noAH = 0, false, false
    for i = 1, #all do
        local e = all[i]
        local excl = MP.IsExcluded(e.id) and true or false
        if not excl then sum = sum + (e.bestValue or 0) end
        if excl == showEx and e.best then
            local t = by[e.best]
            t[#t + 1] = e
            totals[e.best] = totals[e.best] + (e.bestValue or 0)
            shown = shown + 1
            if e.deMissing then noMat = true end
            if e.cmp.noData then noAH = true end
        end
    end

    self.exclBtn:SetShown(nEx > 0)
    self.exclBtn:SetLabel(showEx and L["Retour"] or string.format(L["Exclus (%d)"], nEx))
    for i = 1, #SORTS do Kit.SetActive(self.sortBtns[i], SORTS[i].key == self.sortKey) end

    -- un seul message quand il n'y a rien du tout, au milieu
    local center
    if self.noAPI then
        center = L["API des sacs indisponible"]
    elseif #all == 0 then
        center = self.scanning and L["Lecture des sacs..."] or L["Aucun objet vendable dans les sacs."]
    elseif shown == 0 then
        center = L["Tous tes objets sont exclus."]
    end
    if #all == 0 then
        self.message = ""
    else
        self.message = showEx and L["Objets exclus : jamais proposés à la vente."] or nil
    end
    self:LayoutTop(sum)

    for i = 1, #self.piles do
        local p = self.piles[i]
        local key = p.key
        p.items = by[key]
        local empty = ""
        if center then
            if key == "ah" then empty = center end
        elseif #p.items == 0 then
            if showEx then
                empty = L["Aucun objet exclu ici."]
            elseif key == "de" and noMat then
                empty = L["Prix des matériaux manquants : scanne l'HV."]
            elseif key == "ah" and noAH then
                empty = L["Certains objets n'ont pas de prix : scanne l'HV."]
            else
                empty = L[EMPTY[key]]
            end
        end
        p.empty:SetText(empty)
        local room = p.w - 42
        p.total:SetText(#p.items > 0 and MP.FormatMoney(totals[key], true) or "")
        p.title:SetWidth(0)
        -- pile étroite : le titre et le total rétrécissent ensemble avant qu'on coupe le titre
        for k = 0, 3 do
            p.title:SetFont(Kit.TitleFont(), 12 - k, "")
            p.total:SetFont(Kit.FONT, 12 - k, "")
            if textWidth(p.title) + 6 + textWidth(p.total) <= room then break end
        end
        p.title:SetWidth(max(20, min(ceil(textWidth(p.title)) + 1, room - textWidth(p.total) - 5)))
        self:RenderPile(p)
    end
end

------------------------------------------------------------------------
-- Lecture des sacs
------------------------------------------------------------------------
local JOB = "debags"

function List:Rerender() self:DoRefresh() end

-- actualisation demandée (bouton, sacs, données) : remet le compteur d'essais à zéro
function List:Refresh()
    self.retries = 0
    self:DoRefresh()
end

function List:DoRefresh()
    if not self.frame:IsVisible() then self.dirty = true; return end
    self.dirty = false
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
        self.entries, self.noAPI = {}, true
        self:Layout()
        return
    end
    MP:CancelJob(JOB)
    self.scanning = true
    local list = self
    local DE = MP.DE
    MP:RunJob(JOB, function()
        local entries, pending = {}, false
        for _, bag in ipairs(MP.BagIDs()) do
            local nSlots = C_Container.GetContainerNumSlots(bag) or 0
            for slot = 1, nSlots do
                local ci = C_Container.GetContainerItemInfo(bag, slot)
                local link = ci and ci.hyperlink
                if link then
                    local info = DE:ItemInfo(link)
                    if not info then
                        pending = true
                    elseif info.quality == 0 and MP.settings and MP.settings.ignoreGrey then
                        -- objet gris ignoré (réglage)
                    else
                        local cmp = DE:Compare(link, ci.isBound, ci.stackCount)
                        if cmp.vendor or cmp.ahNet or cmp.de then
                            local level, age = worstLevel(cmp)
                            entries[#entries + 1] = {
                                link = link, id = info.id, bag = bag, slot = slot, count = cmp.count,
                                icon = ci.iconFileID or info.icon, name = info.name, quality = info.quality,
                                vendor = cmp.vendor, ahNet = cmp.ahNet, bound = cmp.bound, unsure = cmp.unsure,
                                de = cmp.de, approx = cmp.approx, deMissing = cmp.disenchantable and cmp.deMissing,
                                best = cmp.best, bestValue = cmp.bestValue, gain = cmp.gain,
                                level = level, age = age, cmp = cmp,
                            }
                        end
                    end
                end
                MP.Yield()
            end
        end
        return { entries = entries, pending = pending }
    end, function(ok, res)
        list.scanning = false
        if ok and type(res) == "table" then
            list.entries = res.entries
            sortEntries(list.entries, list.sortKey)
            if res.pending then wait(list) end
        end
        list:Layout()
    end)
    self:Layout()       -- pendant la lecture : les piles d'avant, ou « Lecture des sacs... » au premier affichage
end
