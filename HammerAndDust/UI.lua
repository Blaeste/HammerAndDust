-- Hammer & Dust : fenêtre HammerAndDustFrame (onglets Prix | Sacs | Options + pied de scan).
-- v1.1 : mise en page entièrement relative (ancres) ; la fenêtre peut être AMARRÉE dans l'HV (UI:Dock / UI:Undock,
-- appelés par l'onglet Hammer & Dust d'AHBar.lua) ou libre hors HV (/hd).
-- Construite au premier affichage (après READY). Se rafraîchit seulement si elle est visible.
local ADDON, MP = ...
local L = MP.L
local Kit = MP.UIKit          -- Theme.lua (chargé avant)
local C = Kit.C

local UI = {}
MP.UI = UI

local W, H = 800, 538                         -- fenêtre libre : la taille de l'HV ; amarrée, la sienne
local BAND_H, TAB_H, FOOT_H, PAD = 28, 48, 22, 8      -- bandeau de titre, rangée des onglets (hauteur du jeu), pied, marge
local TAB_X = 48                              -- les onglets commencent après le portrait rond
local ROW_H, HDR_H, SEARCH_H = 20, 20, 22
local LIST_FRAC, LIST_MIN = 0.60, 400    -- part de la largeur pour la liste (le reste : fiche), minimum en px
local GAP, NAME_X, SCROLL_W = 8, 26, 17       -- marge droite d'une colonne, début du nom, place de la barre de défilement
local MAX_ROWS = 40
local SEARCH_MAX = 300
local RESULT_SHOW = 15 * 60                   -- durée d'affichage du dernier résultat de scan (s)
local DOCK = { l = 3, t = -28, r = -3, b = 3 } -- du bandeau de titre de l'HV à son pied compris
local MONEY_X = 172                           -- amarrée : notre pied commence après la case d'argent de l'HV
local QMARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local FRESH_FALLBACK = { fresh = "40ff40", old = "ffd200", stale = "ff4040", none = "808080" }
local TAB_ALIAS = { prix = "price", price = "price", de = "de", sacs = "de", bags = "de", desenchantement = "de",
    disenchant = "de", options = "options", opt = "options" }
-- colonnes chiffrées de la liste, de gauche à droite ; qty montre aussi le nombre d'annonces (clic droit sur l'en-tête)
-- w = largeur de la case d'en-tête ; money = or, argent et cuivre alignés
local COLS = { { key = "min", w = 86, money = true }, { key = "med", w = 86, money = true }, { key = "chg7", w = 44 }, { key = "qty", w = 46 } }
local DESC_FIRST = { chg7 = true, qty = true, sel = true, age = true }   -- 1er clic : tri décroissant

-- état du scan, mis à jour par les messages SCAN_* (lu aussi par AHBar.lua)
local scan = { running = false, done = 0, total = 0, phase = nil, result = nil, failed = nil, at = nil }
UI.scan = scan

---------------------------------------------------------------------------
-- Petits outils
---------------------------------------------------------------------------
local function UISet()
    local s = MP.settings
    if type(s.ui) ~= "table" then s.ui = {} end
    return s.ui
end

local function fmtNum(v)
    v = math.floor((v or 0) + 0.5)
    return MP.BreakNumber(v)
end

-- "+12 %" vert, "-3 %" rouge
local function Pct(p)
    if not p then return "|cff" .. Kit.Hex(C.mut) .. "-|r" end
    local c = (p >= 0.5 and C.ok) or (p <= -0.5 and C.bad) or C.mut
    if c == C.mut then return "|cff" .. Kit.Hex(c) .. "0 %|r" end
    return string.format("|cff%s%+.0f %%|r", Kit.Hex(c), p)
end

-- "12 s", "5 min", "3 h", "2 j"
local function Duration(sec)
    sec = math.max(0, math.floor(sec or 0))
    if sec < 60 then return string.format(L["%d s"], sec) end
    if sec < 3600 then return string.format(L["%d min"], math.ceil(sec / 60)) end
    if sec < 86400 then return string.format(L["%d h"], math.floor(sec / 3600)) end
    return string.format(L["%d j"], math.floor(sec / 86400))
end
UI.Duration = Duration

local function Ago(ts)
    if not ts or ts <= 0 then return L["jamais"] end
    return string.format(L["il y a %s"], Duration(MP.Now() - ts))
end
UI.Ago = Ago

-- jour (floor(ts/86400), UTC) -> "11/12"
local function DayLabel(day)
    if type(day) ~= "number" then return "" end
    return date("!%d/%m", day * 86400)
end

local QualityRGB = Kit.Quality

local function GetInfo(id)
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(id) end
    if GetItemInfo then return GetItemInfo(id) end
end

local requested = {}

-- nom, qualité, icône, lien, en cache ? (sinon : nom du scan + UNE demande de chargement par id)
local function ItemBasics(id)
    local name, link, quality, _, _, _, _, _, _, icon = GetInfo(id)
    local cached = name ~= nil
    if not name then
        name = (MP.db and MP.db.names and MP.db.names[id]) or ("#" .. tostring(id))
        if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
            requested[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
    end
    if not icon then
        if C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id)
        elseif GetItemIcon then icon = GetItemIcon(id) end
    end
    return name, quality, icon or QMARK, link, cached
end

local function ShowItemTip(owner, id, link)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if link then GameTooltip:SetHyperlink(link)
    elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(id)
    else GameTooltip:SetHyperlink("item:" .. id) end
    GameTooltip:Show()
end

local function SimpleTip(owner, title, line)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title or "", 1, 1, 1)
    if line then GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

-- n'appelle fn qu'une fois par délai, même si demandé plusieurs fois
local pending = {}
local function Later(key, delay, fn)
    if pending[key] then return end
    pending[key] = true
    C_Timer.After(delay, function()
        pending[key] = nil
        fn()
    end)
end

local function IsShown() return UI.frame ~= nil and UI.frame:IsShown() end

-- la fenêtre ferme sur ÉCHAP seulement quand elle est libre (amarrée, c'est l'HV qui ferme)
local function SetSpecial(on)
    if not UISpecialFrames then return end
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == "HammerAndDustFrame" then table.remove(UISpecialFrames, i) end
    end
    if on then tinsert(UISpecialFrames, "HammerAndDustFrame") end
end

---------------------------------------------------------------------------
-- Fraîcheur (SPEC v1.1 : API du Codeur 1 si présente, sinon même définition ici)
---------------------------------------------------------------------------
local function StaleDays() return tonumber(MP.settings and MP.settings.staleDays) or 3 end

local function LevelFromAge(age)
    if type(age) ~= "number" then return "none" end
    if age <= 1 then return "fresh" end
    if age <= StaleDays() then return "old" end
    return "stale"
end

local function FreshHex(level)
    local t = MP.Stats and MP.Stats.FRESH_COLOR
    return (type(t) == "table" and t[level]) or FRESH_FALLBACK[level] or "808080"
end

local function FreshRGB(level)
    local h = FreshHex(level)
    return (tonumber(h:sub(1, 2), 16) or 128) / 255, (tonumber(h:sub(3, 4), 16) or 128) / 255,
        (tonumber(h:sub(5, 6), 16) or 128) / 255
end

local function FreshText(level, age)
    if MP.Stats and MP.Stats.FreshText then return tostring(MP.Stats:FreshText(level, age) or "") end
    if level == "none" then return L["pas de donnée"] end
    return string.format(L["%d j"], age or 0)
end

local function ItemFreshness(itemOrKey, sum)
    if MP.Stats and MP.Stats.Freshness then
        local level, age = MP.Stats:Freshness(itemOrKey)
        if level then return level, age end
    end
    if sum then return LevelFromAge(sum.age), sum.age end
    return "none", nil
end

local function LastScanAge()
    if MP.Scan and MP.Scan.LastScanAge then return MP.Scan:LastScanAge() end
    local last = MP.realm and tonumber(MP.realm.lastScan) or 0
    if last > 0 then return MP.Now() - last end
    return nil
end
UI.LastScanAge = LastScanAge

-- « Dernier scan : il y a 2 j », coloré selon staleDays
local function LastScanText()
    local age = LastScanAge()
    if not age then return "|cff808080" .. L["Aucun scan encore."] .. "|r" end
    local days = age / 86400
    local level = (days <= 1 and "fresh") or (days <= StaleDays() and "old") or "stale"
    return "|cff" .. FreshHex(level) .. string.format(L["Dernier scan : %s"], string.format(L["il y a %s"], Duration(age))) .. "|r"
end

---------------------------------------------------------------------------
-- État du scan (texte, bouton, progression) - partagé avec AHBar.lua
---------------------------------------------------------------------------
function UI.ReasonText(reason, secs)
    if reason == "noah" then return L["Ouvrez l'hôtel des ventes pour scanner."] end
    if reason == "cooldown" then return string.format(L["Prochain scan possible dans %s."], Duration(secs)) end
    if reason == "running" then return L["Un scan est déjà en cours."] end
    if reason == "noapi" then return L["Scan impossible : API de l'hôtel des ventes absente."] end
    -- autres raisons ("test", ...) : texte du module de scan
    if MP.Scan and MP.Scan.ReasonText then return tostring(MP.Scan:ReasonText(reason, secs)) end
    return tostring(reason or "?")
end

-- 1.4.7 : texte court (la barre de l'HV est étroite), et quand réessayer : la demande compte même sans réponse
local FAIL = {
    timeout = "Pas de réponse du serveur",
    lost = "Liste vidée pendant le scan",
    busy = "Un autre addon vient de scanner",
    closed = "HV fermé pendant le scan",
    cancel = "Scan annulé",
    error = "Erreur pendant le scan",
}
local function FailText(reason)
    local text = FAIL[reason] and L[FAIL[reason]] or string.format(L["Échec du scan : %s"], tostring(reason or "?"))
    local left = MP.Scan and MP.Scan.CooldownLeft and MP.Scan:CooldownLeft() or 0
    if left > 0 then text = string.format(L["%s : réessaie dans %s"], text, Duration(left)) end
    if reason == "cancel" then return text end
    return "|cffff6060" .. text .. "|r"
end

local function DoneText(st)
    local secs = string.format("%.1f", tonumber(st.seconds) or 0)
    if MP.lang == "fr" then secs = secs:gsub("%.", ",") end
    return "|cff40ff40" .. string.format(L["Terminé : %s ventes, %s objets en %s s"],
        fmtNum(tonumber(st.auctions) or 0), fmtNum(tonumber(st.items) or 0), secs) .. "|r"
end

-- renvoie texte, libellé du bouton, bouton actif, progression (0-1 ou nil), action ("start"|"cancel"),
-- genre ("running"|"result"|"idle")
function UI:ScanState()
    local S = MP.Scan
    if not (S and S.CanStart) then return L["Module de scan absent."], L["Scan complet"], false, nil, "start", "idle" end
    local running = scan.running
    if S.IsRunning then running = S:IsRunning() and true or false end
    if running then
        local text
        if (scan.total or 0) > 0 then
            text = string.format(scan.phase == "save" and L["Enregistrement %s/%s"] or L["Lecture %s/%s"],
                fmtNum(scan.done), fmtNum(scan.total))
        else
            text = L["Attente du serveur..."]
            local waited, count
            if S.WaitInfo then waited, count = S:WaitInfo() end
            if (scan.arriving or 0) > 0 then
                text = string.format(L["Réception... %s annonces"], fmtNum(count or scan.arriving))
            elseif waited and waited > 0 then
                text = string.format(L["Attente du serveur... %d s"], waited)
            end
        end
        local prog = (scan.total or 0) > 0 and math.min(1, (scan.done or 0) / scan.total) or 0
        return text, L["Annuler"], scan.phase ~= "save", prog, "cancel", "running"
    end
    local ok, reason, secs = S:CanStart()
    local text, kind
    -- résultat / échec affiché 15 min, ensuite « Dernier scan : il y a ... » coloré
    local fresh = scan.at and (MP.Now() - scan.at) < RESULT_SHOW
    if fresh and scan.failed then
        text, kind = FailText(scan.failed), "result"
    elseif fresh and scan.result then
        text, kind = DoneText(scan.result), "result"
    else
        text, kind = LastScanText(), "idle"
        if not ok and reason ~= "cooldown" then text = text .. "  -  " .. UI.ReasonText(reason, secs) end
    end
    local label = L["Scan complet"]
    if not ok and reason == "cooldown" then label = string.format(L["Scan dans %s"], Duration(secs)) end
    return text, label, ok and true or false, (fresh and scan.result) and 1 or nil, "start", kind
end

function UI:ScanButtonClick()
    local S = MP.Scan
    if not S then return end
    local _, _, _, _, action = self:ScanState()
    if action == "cancel" then
        if S.Cancel then S:Cancel() end
        if scan.running then
            scan.running = false
            scan.failed = "cancel"
            scan.at = MP.Now()
        end
        UI:ScanChanged()
        return
    end
    local ok, reason, secs = S:CanStart()
    if ok then S:Start() else MP:Print(UI.ReasonText(reason, secs)) end
end

-- un changement d'état du scan : pied de la fenêtre + barre de l'HV
function UI:ScanChanged()
    self:RefreshFooter()
    if MP.AHBar and MP.AHBar.Refresh then MP.AHBar:Refresh() end
end

MP:On("SCAN_START", function()
    scan.running, scan.done, scan.total, scan.phase = true, 0, 0, nil
    scan.result, scan.failed, scan.arriving = nil, nil, 0
    UI:RefreshFooter()
end)
MP:On("SCAN_WAIT", function(_, arriving)
    scan.arriving = tonumber(arriving) or 0
    UI:ScanChanged()
end)
-- demande vue (la nôtre ou celle d'un autre addon) : le bouton passe en compte à rebours
MP:On("SCAN_REQUESTED", function() UI:ScanChanged() end)
MP:On("SCAN_PROGRESS", function(done, total, phase)
    scan.running = true
    scan.done, scan.total, scan.phase = tonumber(done) or 0, tonumber(total) or 0, phase
    UI:RefreshFooter()
end)
MP:On("SCAN_DONE", function(stats)
    scan.running = false
    scan.result = type(stats) == "table" and stats or {}
    scan.failed = nil
    scan.at = MP.Now()
    UI.finishing = IsShown() and UI.footBar and UI.footBar:IsShown() and Kit.AnimOn() or nil     -- la barre pleine reste le temps de l'éclat
    UI:RefreshFooter()
    if UI.finishing then
        UI.footBar:SetValue(1)
        UI.footBar:Burst()
        C_Timer.After(0.9, function()
            UI.finishing = nil
            UI:RefreshFooter()
        end)
    end
end)
MP:On("SCAN_FAILED", function(reason)
    scan.running = false
    scan.failed = reason or "?"
    scan.result = nil
    scan.at = MP.Now()
    UI:RefreshFooter()
end)

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------
local BuildFrame, BuildPrice, BuildOptions, BuildFooter

-- construit la fenêtre une fois ; si ça plante, l'erreur est SIGNALÉE (MP.SafeCall) et on ne garde rien
function UI:Build()
    if self.frame then return true end
    if not MP.db then return false end
    local ok = MP.SafeCall(BuildFrame, self)
    if not ok then
        if self.frame then self.frame:Hide() end
        self.frame = nil
        return false
    end
    return true
end

BuildFrame = function(self)
    local f = CreateFrame("Frame", "HammerAndDustFrame", UIParent)
    self.frame = f
    f:SetSize(W, H)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    if f.SetClampRectInsets then f:SetClampRectInsets(0, 0, 10, 0) end     -- le logo dépasse en haut
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) if not UI.docked then s:StartMoving() end end)
    f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        UI:SavePosition()
    end)
    f:Hide()
    -- corps : pierre du jeu, sous les onglets (amarrée, le haut reste celui de l'HV, avec son portrait)
    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("BOTTOMRIGHT")
    body:SetFrameLevel(f:GetFrameLevel())
    Kit.Rock(body, 0.8)
    self.body = body
    -- fin trait gris du jeu sous les onglets
    local line = body:CreateTexture(nil, "BORDER")
    line:SetHeight(3)
    line:SetPoint("TOPLEFT", 4, 1)
    line:SetPoint("TOPRIGHT", -4, 1)
    if not Kit.AtlasCrop(line, "_UI-Frame-InnerTopTile", 0, 1, 0, 1) then Kit.Fill(line, { 0.3, 0.3, 0.3 }) end

    -- fenêtre libre : cadre, portrait (notre logo), titre et croix du jeu
    local chrome = CreateFrame("Frame", nil, f)
    chrome:SetAllPoints()
    self.chrome = chrome
    local band = CreateFrame("Frame", nil, chrome)
    band:SetPoint("TOPLEFT", 2, 0)
    band:SetPoint("TOPRIGHT", -2, 0)
    band:SetHeight(BAND_H + TAB_H)
    Kit.Rock(band, 0.8)
    local frame = Kit.WindowFrame(chrome, true)
    frame:SetFrameLevel(f:GetFrameLevel() + 30)
    local title = Kit.Title(frame, 12)
    title:SetPoint("TOP", frame, "TOP", 0, -5)
    title:SetText("Hammer & Dust")
    self.titleText = title

    -- logo (le nôtre) dans le rond du cadre ; survol = version, royaume
    local logo = CreateFrame("Frame", nil, chrome)
    logo:SetSize(56, 56)
    logo:SetPoint("CENTER", f, "TOPLEFT", 25, -22)
    logo:SetFrameLevel(f:GetFrameLevel() + 25)
    logo.tex = logo:CreateTexture(nil, "ARTWORK")
    logo.tex:SetAllPoints()
    logo.tex:SetTexture(Kit.LOGO)
    logo:EnableMouse(true)
    logo:RegisterForDrag("LeftButton")
    logo:SetScript("OnDragStart", function() f:StartMoving() end)
    logo:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        UI:SavePosition()
    end)
    logo:SetScript("OnEnter", function(s)
        SimpleTip(s, "Hammer & Dust " .. tostring(MP.version or ""), string.format(L["Royaume : %s"], tostring(MP.realmKey or "?")))
    end)
    logo:SetScript("OnLeave", GameTooltip_Hide)
    self.logo = logo

    local close = Kit.Close(frame, 24)
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 1, 1)
    close:SetScript("OnClick", function() f:Hide() end)
    self.closeBtn = close

    -- rangée d'onglets
    local tabs = CreateFrame("Frame", nil, f)
    tabs:SetHeight(TAB_H)
    tabs:SetFrameLevel(f:GetFrameLevel() + 12)
    self.tabRow = tabs

    -- bandeau « MODE TEST » (données factices jusqu'au /reload), mis à jour à l'affichage
    local testBadge = CreateFrame("Frame", nil, tabs)
    testBadge:SetSize(76, 15)
    local tbg = testBadge:CreateTexture(nil, "BACKGROUND")
    tbg:SetAllPoints()
    tbg:SetColorTexture(0.75, 0.1, 0.1, 0.9)
    local tfs = Kit.Text(testBadge, 10)
    tfs:SetPoint("CENTER")
    tfs:SetJustifyH("CENTER")
    tfs:SetText(L["MODE TEST"])
    testBadge:Hide()
    self.testBadge = testBadge

    SetSpecial(true)
    self:RestorePosition()

    self.tabButtons = {}
    self.tabOrder = { "price", "de", "options" }
    local LABEL = { price = L["Prix"], de = L["Sacs"], options = L["Options"] }
    local prevTab
    for _, key in ipairs(self.tabOrder) do
        local b = Kit.Tab(tabs, LABEL[key])
        b:SetPoint("BOTTOMLEFT", prevTab or tabs, prevTab and "BOTTOMRIGHT" or "BOTTOMLEFT", prevTab and -6 or TAB_X, 0)
        prevTab = b
        b:SetScript("OnClick", function() UI:SelectTab(key) end)
        self.tabButtons[key] = b
    end
    self.lastTab = prevTab
    testBadge:SetPoint("BOTTOMLEFT", prevTab, "TOPLEFT", 0, 3)

    -- zone des onglets, ancrée directement sur la fenêtre (1.1.6 : un ancrage sur un bouton donnait 0x0 en jeu)
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(BAND_H + TAB_H + 6))
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, FOOT_H + 9)
    self.content = content
    self.panes = {}
    for _, key in ipairs(self.tabOrder) do
        local p = CreateFrame("Frame", nil, content)
        p:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        p:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
        p:Hide()
        self.panes[key] = p
    end
    BuildPrice(self, self.panes.price)
    BuildOptions(self, self.panes.options)
    BuildFooter(self, f)          -- l'onglet Sacs est construit à sa première ouverture
    self:ApplyChrome()

    f:SetScript("OnShow", function() UI:OnShow() end)
    f:SetScript("OnHide", function() UI:OnHide() end)
end

-- en-tête de colonne du jeu, cliquable (tri) ; alt = autre valeur de la même colonne, au clic droit
local function HeaderButton(parent, text, key, width, alt, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(HDR_H)
    if width then b:SetWidth(width) end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Kit.HeaderCell(b)
    local fs = Kit.Title(b, 10, C.ink)
    fs:SetPoint("LEFT", 8, 0)
    b.label, b.title, b.key = fs, text, key
    b.arrow = Kit.SortArrow(b, fs)
    fs:SetText(text)
    b:SetScript("OnClick", function(s, btn)
        if btn == "RightButton" and alt then alt(s) else UI:SetSort(s.key) end
    end)
    b:SetScript("OnEnter", function(s)
        s.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        if tip then SimpleTip(s, s.title, tip) end
    end)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
        UI:PaintHeaders()
    end)
    return b
end

-- onglet Prix : recherche + liste à gauche, fiche et graphique à droite
BuildPrice = function(self, p)
    local left = CreateFrame("Frame", nil, p)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(410)
    -- la largeur de la liste suit celle du volet (fenêtre libre ou amarrée)
    p:SetScript("OnSizeChanged", function(_, w)
        left:SetWidth(math.max(LIST_MIN, math.floor((tonumber(w) or 776) * LIST_FRAC)))
    end)
    self.listPane = left

    local box = Kit.Edit(left, 100, SEARCH_H, 11, true)
    box:SetPoint("BOTTOMLEFT", self.lastTab, "BOTTOMRIGHT", 18, 5)      -- à côté des onglets, comme la recherche du jeu
    box:SetWidth(250)
    box:SetFrameLevel(self.tabRow:GetFrameLevel() + 2)
    box:SetTextInsets(24, 80, 0, 0)
    box:SetMaxLetters(60)
    local hint = Kit.Text(box, 11, C.mut[1], C.mut[2], C.mut[3])
    hint:SetPoint("LEFT", 24, 0)
    hint:SetText(L["Rechercher un objet"])
    local count = Kit.Text(box, 10, C.mut[1], C.mut[2], C.mut[3])
    count:SetPoint("RIGHT", -10, 0)
    count:SetJustifyH("RIGHT")
    self.countText = count
    local function updHint() hint:SetShown(box:GetText() == "" and not box:HasFocus()) end
    box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    box:SetScript("OnEditFocusGained", updHint)
    box:SetScript("OnEditFocusLost", updHint)
    box:SetScript("OnTextChanged", function()
        updHint()
        Later("search", 0.25, function() if IsShown() then UI:RunSearch(false) end end)
    end)
    self.searchBox = box

    local list = CreateFrame("Frame", nil, left)
    list:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -HDR_H + 1)
    list:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -SCROLL_W, 0)
    Kit.Panel(list)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) UI:ScrollList(-(delta or 0) * 3) end)

    -- en-têtes : Objet | Min | Médiane | 7 j | Qté (ou annonces), ancrés de droite à gauche
    local hdr = CreateFrame("Frame", nil, left)
    hdr:SetPoint("TOPLEFT", 2, 0)
    hdr:SetPoint("TOPRIGHT", -SCROLL_W - 1, 0)
    hdr:SetHeight(HDR_H)
    local TITLES = { min = L["Min"], med = L["Médiane"], chg7 = L["7 j"], qty = L["Qté"] }
    self.headers = {}
    local prevH
    for c = #COLS, 1, -1 do
        local col = COLS[c]
        local b
        if col.key == "qty" then
            -- 1.5.0 : « Ann. » n'a plus sa colonne ; clic droit sur Qté pour l'afficher à la place (et trier dessus)
            b = HeaderButton(hdr, TITLES.qty, "qty", col.w, function(s)
                UISet().showSel = not UISet().showSel
                UI:SyncQtyColumn()
                UI:SetSort(s.key, true)
            end, L["Clic droit : objets en vente ou nombre d'annonces."])
        else
            b = HeaderButton(hdr, TITLES[col.key], col.key, col.w)
        end
        if prevH then b:SetPoint("RIGHT", prevH, "LEFT", 1, 0) else b:SetPoint("RIGHT", hdr, "RIGHT", 0, 0) end
        self.headers[col.key] = b
        prevH = b
    end
    local nameH = HeaderButton(hdr, L["Objet"], "name", nil, function() UI:SetSort("age") end,
        L["Clic droit : trier par âge du prix."])
    nameH:SetPoint("LEFT", hdr, "LEFT", 0, 0)
    nameH:SetPoint("RIGHT", prevH, "LEFT", 1, 0)
    self.headers.name = nameH
    if UISet().sortKey == "sel" then UISet().showSel = true end      -- tri gardé d'une version avec la colonne « Ann. »
    self:SyncQtyColumn()

    -- corps : lignes recyclées, leur nombre suit la hauteur
    local body = CreateFrame("Frame", nil, list)
    body:SetPoint("TOPLEFT", list, "TOPLEFT", 3, -4)
    body:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -3, 3)
    self.listBody = body
    self.rows = {}
    self.visibleRows = 0
    body:SetScript("OnSizeChanged", function() UI:LayoutRows() end)
    local empty = Kit.Text(body, 11, C.mut[1], C.mut[2], C.mut[3])
    empty:SetPoint("TOPLEFT", 8, -10)
    empty:SetPoint("TOPRIGHT", -8, -10)
    empty:SetWordWrap(true)
    empty:SetSpacing(4)
    empty:Hide()
    self.emptyText = empty

    local sb = Kit.ScrollBar(list)
    sb:EnableMouseWheel(true)
    sb:SetScript("OnMouseWheel", function(_, delta) UI:ScrollList(-(delta or 0) * 3) end)
    sb:SetPoint("TOPLEFT", list, "TOPRIGHT", 5, -13)
    sb:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 5, 13)
    sb:SetMinMaxValues(0, 0)
    sb:SetValueStep(1)
    if sb.SetObeyStepOnDrag then sb:SetObeyStepOnDrag(true) end
    sb:SetValue(0)
    sb:SetScript("OnValueChanged", function(_, v)
        if UI.updatingList then return end      -- valeur posée par UpdateList elle-même
        local off = math.floor((v or 0) + 0.5)
        if off ~= UI.listOffset then
            UI.listOffset = off
            UI:UpdateList()
        end
    end)
    self.scrollBar = sb
    self.listOffset = 0
    self.data = {}

    -- fiche de l'objet (à droite de la liste)
    local card = CreateFrame("Frame", nil, p)
    local sheet = CreateFrame("Frame", nil, p)
    sheet:SetPoint("TOPLEFT", left, "TOPRIGHT", 5, 0)
    sheet:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    Kit.Panel(sheet, nil, "sell-left")
    card:SetParent(sheet)
    card:SetPoint("TOPLEFT", sheet, "TOPLEFT", 9, -8)
    card:SetPoint("BOTTOMRIGHT", sheet, "BOTTOMRIGHT", -9, 7)
    self.card = card
    local icon = Kit.Icon(card, 32, "Button")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetScript("OnEnter", function(s) if UI.itemID then ShowItemTip(s, UI.itemID, UI.itemLink) end end)
    icon:SetScript("OnLeave", GameTooltip_Hide)
    self.itemIcon = icon
    local name = Kit.Title(card, 13, C.ink)
    name:SetPoint("TOPLEFT", card, "TOPLEFT", 42, -3)
    name:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -3)
    self.itemName = name
    local sub = Kit.Text(card, 10, C.mut[1], C.mut[2], C.mut[3])
    sub:SetPoint("TOPLEFT", card, "TOPLEFT", 42, -20)
    sub:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -20)
    self.itemSub = sub
    -- survol du nom et de la ligne du dessous : tous les chiffres (médiane, moyenne, MM, tendance)
    local info = CreateFrame("Frame", nil, card)
    info:SetPoint("TOPLEFT", card, "TOPLEFT", 38, 0)
    info:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", 0, -34)
    info:EnableMouse(true)
    info:SetScript("OnEnter", function(s) UI:ShowStats(s) end)
    info:SetScript("OnLeave", GameTooltip_Hide)

    -- la phrase : quoi faire, et combien ça rapporte de plus
    local say = Kit.Title(card, 15)
    say:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -42)
    self.sayTitle = say
    local why = Kit.Text(card, 11, C.ink[1], C.ink[2], C.ink[3])
    why:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -61)
    why:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -61)
    self.sayText = why
    local warn = CreateFrame("Frame", nil, card)
    warn:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -75)
    warn:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -75)
    warn:SetHeight(13)
    warn:EnableMouse(true)
    warn.text = Kit.Text(warn, 10)
    warn.text:SetPoint("LEFT")
    warn.text:SetPoint("RIGHT")
    warn:SetScript("OnEnter", function(s)
        if not s.notes or #s.notes < 1 then return end
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        for _, n in ipairs(s.notes) do GameTooltip:AddLine(n[1], FreshRGB(n[2])) end
        GameTooltip:Show()
    end)
    warn:SetScript("OnLeave", GameTooltip_Hide)
    self.warn = warn

    -- matériaux du désenchantement, tout en bas
    if MP.DEPanel and MP.DEPanel.CreateMaterials then
        local mats = MP.DEPanel:CreateMaterials(card)
        mats.frame:ClearAllPoints()
        mats.frame:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
        mats.frame:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, 0)
        mats.onResize = function() UI:LayoutCard() end
        self.mats = mats
    end

    -- périodes à gauche, tendance à droite
    local ax = CreateFrame("Frame", nil, card)
    ax:SetHeight(18)
    self.axis = ax
    self.rangeButtons = {}
    local prev
    for _, d in ipairs({ 7, 30, 90 }) do
        local b = Kit.Link(ax, string.format(L["%d jours"], d))
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", ax, "LEFT", -4, 0) end
        local days = d
        b:SetScript("OnClick", function()
            UISet().days = days
            UI:UpdateItem(true)
        end)
        self.rangeButtons[d] = b
        prev = b
    end
    local trend = Kit.Text(ax, 10, C.mut[1], C.mut[2], C.mut[3])
    trend:SetPoint("RIGHT", ax, "RIGHT", 0, 0)
    trend:SetPoint("LEFT", prev, "RIGHT", 6, 0)
    trend:SetJustifyH("RIGHT")
    self.trendText = trend
    local thover = CreateFrame("Frame", nil, ax)
    thover:SetPoint("TOPLEFT", prev, "TOPRIGHT", 6, 0)
    thover:SetPoint("BOTTOMRIGHT", ax, "BOTTOMRIGHT", 0, 0)
    thover:EnableMouse(true)
    thover:SetScript("OnEnter", function(s) UI:ShowStats(s) end)
    thover:SetScript("OnLeave", GameTooltip_Hide)

    self.graph = MP.Graph:Create(card)
    self:LayoutCard()
end

-- le graphique prend la place entre la phrase (ou l'avertissement) et les périodes ; les matériaux restent en bas
function UI:LayoutCard()
    if not self.graph then return end
    local card, ax, g = self.card, self.axis, self.graph.frame
    local mh = self.mats and self.mats.frame:IsShown() and (self.mats.frame:GetHeight() or 0) or 0
    if mh < 2 then mh = 0 else mh = mh + 7 end
    ax:ClearAllPoints()
    ax:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, mh)
    ax:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, mh)
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", card, "TOPLEFT", 0, self.warn:IsShown() and -92 or -79)
    g:SetPoint("BOTTOMRIGHT", ax, "TOPRIGHT", 0, 2)
end

-- choix rapide du contenu des infobulles : Complet = tout, Compact = prix et meilleur choix
local TIP_KEYS = { "tooltip", "tipMedian", "tipQty", "tipTrend", "tipFresh", "tipStack",
    "tooltipDE", "tipCompare", "tipBest", "tipWarn" }
local TIP_COMPACT = { tooltip = true, tooltipDE = true, tipBest = true }
local function tipPreset()
    local full, compact = true, true
    for _, k in ipairs(TIP_KEYS) do
        local on = MP.settings[k] and true or false
        if not on then full = false end
        if on ~= (TIP_COMPACT[k] or false) then compact = false end
    end
    return full and "full" or compact and "compact" or nil
end

-- onglet Options : à gauche l'HV et les infobulles, à droite les seuils, la langue, les données et le reste
BuildOptions = function(self, p)
    self.checks = {}
    self.tipParents = {}                       -- [clé] = case dont elle dépend : grisée si celle-ci est décochée
    local function check(parent, key, text)
        local c = Kit.Check(parent, text)
        c:SetScript("OnClick", function(s)
            local on = s:GetChecked() and true or false
            if key == "minimap" then
                MP.settings.minimap = MP.settings.minimap or {}
                MP.settings.minimap.hide = not on
                if MP.Minimap and MP.Minimap.Update then MP.Minimap:Update() end
            else
                MP.settings[key] = on
                if key == "animations" then Kit.SetQuiet(scan.running) end
                if key == "dockInAH" and MP.AHBar and MP.AHBar.ApplySetting then MP.AHBar:ApplySetting() end
                UI:UpdateTipOptions()
            end
        end)
        self.checks[key] = c
        return c
    end

    local lp = CreateFrame("Frame", nil, p)
    lp:SetPoint("TOPLEFT")
    lp:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -3, 0)
    Kit.Panel(lp, nil, "sell-left")
    local order = {}                           -- { titre } ou { ligne = case(s) ou texte }, de haut en bas
    local function heading(text)
        local head = Kit.Title(lp, 12)
        head:SetText(text)
        local rule = Kit.Rule(lp)
        rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
        rule:SetPoint("RIGHT", lp, "RIGHT", -14, 0)
        order[#order + 1] = { head = head }
    end
    local function row(key, text)
        order[#order + 1] = { x = 14, check(lp, key, text) }
    end
    -- cases sous une autre, par deux
    local function sub(parentKey, k1, t1, k2, t2)
        local r = { x = 34, check(lp, k1, t1), k2 and check(lp, k2, t2) }
        self.tipParents[k1] = parentKey
        if k2 then self.tipParents[k2] = parentKey end
        order[#order + 1] = r
    end
    -- « texte   choix  choix  choix »
    local function choice(text, list, onClick)
        local lab = Kit.Title(lp, 10)
        lab:SetText(text)
        local buttons, prev = {}, nil
        for _, o in ipairs(list) do
            local b = Kit.Link(lp, o[2], 18)
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", lab, "RIGHT", 6, 0) end
            local code = o[1]
            b:SetScript("OnClick", function() onClick(code); UI:UpdateOptions() end)
            buttons[code] = b
            prev = b
        end
        order[#order + 1] = { x = 14, label = lab }
        return buttons
    end

    heading(L["À l'hôtel des ventes"])
    row("dockInAH", L["Ajouter l'onglet Hammer & Dust"])
    row("autoScan", L["Lancer un scan complet à l'ouverture"])
    row("ahOpenBags", L["Ouvrir directement sur mes sacs"])

    heading(L["Dans les infobulles"])
    self.keyButtons = choice(L["Afficher :"], {
        { "always", L["Toujours"] }, { "shift", L["Maj"] }, { "ctrl", "Ctrl" }, { "alt", "Alt" },
    }, function(code) MP.settings.tipKey = code end)
    for code, b in pairs(self.keyButtons) do
        if code ~= "always" then
            b:HookScript("OnEnter", function(s)
                SimpleTip(s, L["Seulement en maintenant cette touche"],
                    code == "shift" and L["Maj montre aussi le détail des matériaux, si sa case est cochée."] or nil)
            end)
            b:HookScript("OnLeave", GameTooltip_Hide)
        end
    end
    self.presetButtons = choice(L["Contenu :"], {
        { "full", L["Complet"] }, { "compact", L["Compact"] },
    }, function(code)
        for _, k in ipairs(TIP_KEYS) do MP.settings[k] = code == "full" or TIP_COMPACT[k] or false end
    end)
    row("tooltip", L["Prix des objets"])
    sub("tooltip", "tipMedian", L["Médiane"], "tipQty", L["Quantité en vente"])
    sub("tooltip", "tipTrend", L["Tendance sur 7 jours"], "tipFresh", L["Fraîcheur du prix"])
    sub("tooltip", "tipStack", L["Total de la pile"])
    row("tooltipDE", L["Marchand, HV ou désenchantement"])
    sub("tooltipDE", "tipBest", L["Meilleur choix"], "tipCompare", L["Les trois valeurs"])
    sub("tooltipDE", "tipWarn", L["Avertissements"], "deDetailShift", L["Matériaux avec Maj"])
    row("warnNoData", L["Prévenir quand un objet n'a aucun prix"])
    row("hideSellPrice", L["Masquer la ligne \"Prix de vente\" du jeu"])
    row("shortTradeTimer", L["Raccourcir le texte d'échange de groupe (bleu)"])

    -- l'écart se serre si la fenêtre est basse (amarrée dans l'HV)
    local rows = #order - 2
    local function layoutChecks(h)
        h = (tonumber(h) or 410) - 20
        local step = math.max(17, math.min(22, math.floor((h - 2 * 22 - 6) / rows)))
        local gap = math.max(6, math.min(16, h - 2 * 22 - rows * step))
        local half = math.floor(((lp:GetWidth() or 0) - 34) / 2)
        if half < 100 then half = 170 end
        local y, first = -10, true
        for _, o in ipairs(order) do
            if o.head then
                if not first then y = y - gap end
                first = false
                o.head:SetPoint("TOPLEFT", 14, y)
                y = y - 22
            else
                local cy = y - math.floor((step - 17) / 2)
                if o.label then o.label:SetPoint("TOPLEFT", o.x, cy - 3) end
                if o[1] then o[1]:SetPoint("TOPLEFT", o.x, cy) end
                if o[2] then o[2]:SetPoint("TOPLEFT", o.x + half, cy) end
                y = y - step
            end
        end
    end
    layoutChecks()
    p:SetScript("OnSizeChanged", function(_, _, h) layoutChecks(h) end)

    -- colonne de droite
    local rp = CreateFrame("Frame", nil, p)
    rp:SetPoint("TOPLEFT", p, "TOP", 3, 0)
    rp:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    Kit.Panel(rp, nil, "sell-right")
    local r = CreateFrame("Frame", nil, rp)
    r:SetPoint("TOPLEFT", 14, -8)
    r:SetPoint("BOTTOMRIGHT", -14, 8)
    local function header(text, y)
        local fs = Kit.Title(r, 12)
        fs:SetPoint("TOPLEFT", 0, y)
        fs:SetText(text)
        local rule = Kit.Rule(r)
        rule:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
        rule:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    end
    -- « texte [champ] texte   Défaut » ; unit = diviseur entre la valeur gardée et le nombre affiché
    self.numBoxes = {}
    local function numberRow(y, before, key, after, unit, letters)
        local lab = Kit.Title(r, 10)
        lab:SetPoint("TOPLEFT", 0, y - 4)
        lab:SetText(before)
        local box = Kit.Edit(r, 42, 20)
        box:SetPoint("LEFT", lab, "RIGHT", 8, 0)
        box:SetNumeric(true)
        box:SetMaxLetters(letters)
        box:SetJustifyH("RIGHT")
        box.unit = unit
        local function set(v)
            MP.settings[key] = v
            box:SetText(tostring(math.floor(v / unit)))
            MP:Fire("DB_UPDATED")
        end
        local function save(s)
            local v = math.max(0, math.floor(tonumber(s:GetText()) or 0))
            s:ClearFocus()
            -- rien de changé (ou perte du focus après Entrée) : pas de rafraîchissement inutile
            if v == math.floor((tonumber(MP.settings[key]) or 0) / unit) then s:SetText(tostring(v)) else set(v * unit) end
        end
        box:SetScript("OnEnterPressed", save)
        box:SetScript("OnEditFocusGained", function(s) s:HighlightText() end)
        box:SetScript("OnEditFocusLost", function(s) s:HighlightText(0, 0); save(s) end)
        box:SetScript("OnEscapePressed", function(s)          -- annule la saisie
            s:SetText(tostring(math.floor((tonumber(MP.settings[key]) or 0) / unit)))
            s:ClearFocus()
        end)
        local lab2 = Kit.Title(r, 10)
        lab2:SetPoint("LEFT", box, "RIGHT", 8, 0)
        lab2:SetText(after)
        local def = Kit.Link(r, L["Défaut"], 18)
        def:SetPoint("LEFT", lab2, "RIGHT", 8, 0)
        def:SetScript("OnClick", function() set(MP.defaults[key]) end)
        self.numBoxes[key] = box
    end
    header(L["Seuils"], -4)
    numberRow(-28, L["Conseiller à partir de"], "minGain", L["pa de gain"], 100, 5)
    numberRow(-52, L["Prévenir sous"], "lowVolume", L["annonces (0 = jamais)"], 1, 3)
    numberRow(-76, L["Prévenir à"], "undercutPct", L["% sous la médiane (0 = jamais)"], 1, 3)

    header(L["Langue"], -112)
    self.langButtons = {}
    local prev
    for _, l in ipairs({ { "auto", L["Auto"] }, { "fr", "Français" }, { "en", "English" } }) do
        local b = Kit.Link(r, l[2], 18)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", -4, -134) end
        local code = l[1]
        b:SetScript("OnClick", function()
            MP.settings.lang = code
            UI:UpdateOptions()
            MP:Print(L["Langue changée : tapez /reload pour l'appliquer."])
        end)
        self.langButtons[code] = b
        prev = b
    end
    local note = Kit.Text(r, 10, C.mut[1], C.mut[2], C.mut[3])
    note:SetPoint("LEFT", prev, "RIGHT", 10, 0)
    note:SetText(L["(appliquée après /reload)"])

    header(L["Prix enregistrés"], -172)
    local info = Kit.Text(r, 11, C.ink[1], C.ink[2], C.ink[3])
    info:SetPoint("TOPLEFT", 0, -196)
    info:SetPoint("TOPRIGHT", 0, -196)
    info:SetWordWrap(true)
    info:SetSpacing(4)
    self.optInfo = info
    local reset = Kit.Button(r, L["Effacer ces prix"], nil, 22, "red")
    reset:FitWidth(34)
    reset:SetPoint("TOPLEFT", 0, -250)
    reset:SetScript("OnClick", function() UI:ConfirmReset() end)

    header(L["Ailleurs"], -290)
    for i, o in ipairs({
        { "minimap", L["Bouton autour de la minicarte"] },
        { "merchantWindow", L["Conseils chez le marchand"] },
        { "ignoreGrey", L["Ignorer les objets gris"] },
        { "animations", L["Animations"] },
    }) do
        check(r, o[1], o[2]):SetPoint("TOPLEFT", 0, -312 - (i - 1) * 19)
    end
    local ver = Kit.Text(r, 10, C.mut[1], C.mut[2], C.mut[3])
    ver:SetPoint("BOTTOMRIGHT", 0, 4)
    ver:SetText("Hammer & Dust " .. tostring(MP.version or ""))
end

-- pied : état du scan + bouton ; pendant un scan, le texte est posé sur la barre de progression du jeu
BuildFooter = function(self, f)
    local foot = CreateFrame("Frame", nil, f)
    foot:SetHeight(FOOT_H)
    self.foot = foot
    local btn = Kit.Button(foot, L["Scan complet"], 150, 20, "red")
    btn:SetPoint("RIGHT", -1, 0)
    btn:SetScript("OnClick", function() UI:ScanButtonClick() end)
    btn:HookScript("OnEnter", function(s)
        SimpleTip(s, L["Scan complet"], L["Lit tout l'hôtel des ventes en une requête (une fois toutes les 15 min)."])
    end)
    btn:HookScript("OnLeave", GameTooltip_Hide)
    self.scanBtn = btn
    local bar = Kit.Progress(foot, 13)
    bar:SetPoint("LEFT", 4, 0)
    bar:SetPoint("RIGHT", btn, "LEFT", -12, 0)
    bar:Hide()
    local over = CreateFrame("Frame", nil, foot)
    over:SetAllPoints()
    over:SetFrameLevel(bar:GetFrameLevel() + 3)
    local text = Kit.Text(over, 11, C.mut[1], C.mut[2], C.mut[3])
    text:SetPoint("LEFT", 10, 0)
    text:SetPoint("RIGHT", btn, "LEFT", -16, 0)
    self.footText = text
    self.footBar = bar
end

---------------------------------------------------------------------------
-- Libre / amarrée
---------------------------------------------------------------------------
-- libre : cadre, portrait, titre et croix du jeu ; amarrée : seulement nos onglets, dans la place vide sous le
-- titre de l'HV (le cadre, le portrait et le fond du haut sont les siens)
function UI:ApplyChrome()
    local docked = self.docked and true or false
    local top = docked and 0 or BAND_H
    self.chrome:SetShown(not docked)
    self.tabRow:ClearAllPoints()
    self.tabRow:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, -top)
    self.tabRow:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", 0, -top)
    self.body:ClearAllPoints()
    self.body:SetPoint("TOPLEFT", self.frame, "TOPLEFT", docked and 0 or 2, -(top + TAB_H))
    self.body:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", docked and 0 or -2, docked and 25 or 5)
    local low = docked and 2 or 9                  -- amarrée : dans le pied de l'HV ; libre : au-dessus du bord du cadre
    if self.foot then
        self.foot:ClearAllPoints()
        self.foot:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", docked and MONEY_X or 4, low)
        self.foot:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", docked and -5 or -8, low)
    end
    if self.content then
        self.content:ClearAllPoints()
        self.content:SetPoint("TOPLEFT", self.frame, "TOPLEFT", docked and PAD - DOCK.l or PAD, -(top + TAB_H + 6))
        self.content:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", docked and -PAD - DOCK.r or -PAD, FOOT_H + low + (docked and 4 or 3))
    end
end

-- amarre la fenêtre dans la zone de contenu de l'HV (host = AuctionHouseFrame) et l'affiche
function UI:Dock(host)
    if not host or not self:Build() then return false end
    local f = self.frame
    if not self.docked then
        self.docked = true
        SetSpecial(false)
        f:SetParent(host)
        f:SetToplevel(false)            -- un clic ne doit pas la monter devant le cadre du jeu
        f:SetFrameStrata(host:GetFrameStrata() or "HIGH")
        f:SetFrameLevel(math.min(9000, (host:GetFrameLevel() or 1) + 100))   -- au-dessus des panneaux d'autres addons
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", host, "TOPLEFT", DOCK.l, DOCK.t)
        f:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", DOCK.r, DOCK.b)
        self:ApplyChrome()
    end
    if f:IsShown() then self:SelectTab(self.tab or "price") else f:Show() end
    return true
end

-- retour à la fenêtre libre (cachée), à sa position sauvegardée
function UI:Undock()
    if not (self.frame and self.docked) then return end
    local f = self.frame
    self.docked = false
    f:Hide()
    f:SetParent(UIParent)
    f:SetToplevel(true)
    f:SetFrameStrata("HIGH")
    f:SetSize(W, H)
    self:RestorePosition()
    SetSpecial(true)
    self:ApplyChrome()
end

function UI:IsDocked() return self.docked and true or false end

---------------------------------------------------------------------------
-- Position (fenêtre libre seulement)
---------------------------------------------------------------------------
function UI:SavePosition()
    if self.docked then return end
    local p, _, rp, x, y = self.frame:GetPoint()
    if p then UISet().point = { p, rp or p, x or 0, y or 0 } end
end

function UI:RestorePosition()
    local f = self.frame
    f:ClearAllPoints()
    local pt = UISet().point
    if type(pt) == "table" and type(pt[1]) == "string" then
        f:SetPoint(pt[1], UIParent, type(pt[2]) == "string" and pt[2] or pt[1], tonumber(pt[3]) or 0, tonumber(pt[4]) or 0)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
end

---------------------------------------------------------------------------
-- Affichage / onglets
---------------------------------------------------------------------------
function UI:OnShow()
    if self.testBadge then self.testBadge:SetShown(MP.testMode and true or false) end
    self:SelectTab(self.tab or UISet().tab or "price")
    -- compte à rebours du bouton de scan (seulement fenêtre visible)
    if not self.ticker and C_Timer and C_Timer.NewTicker then
        self.ticker = C_Timer.NewTicker(5, function()
            UI:RefreshFooter()
            if UI.tab == "options" then UI:UpdateOptions() end
        end)
    end
end

function UI:OnHide()
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
    if self.searchBox then self.searchBox:ClearFocus() end
end

function UI:SelectTab(key)
    key = TAB_ALIAS[key or ""] or "price"
    local changed = self.shownTab ~= key
    self.tab, self.shownTab = key, key
    UISet().tab = key
    for k, pane in pairs(self.panes) do pane:SetShown(k == key) end
    for k, b in pairs(self.tabButtons) do b:SetSelected(k == key) end
    if changed and self.panes[key]:IsVisible() then Kit.FadeIn(self.panes[key], "tab", 0.18, self.panes[key]) end
    if key == "price" then
        if not self.itemID and UISet().lastItem then self:SetItem(UISet().lastItem) end
        self:LayoutRows()
        self:RunSearch(true)
        self:UpdateItem()
    elseif key == "de" then
        self:EnsureDE()
        if self.deList and self.deList.Refresh then self.deList:Refresh() end
    else
        self:UpdateOptions()
    end
    self:RefreshFooter()
end

-- HV ouvert + option : on passe par l'onglet Hammer & Dust de l'HV ; sinon fenêtre libre
function UI:Show(tab)
    if not self:Build() then
        if not MP.db then MP:Print(L["Pas encore prêt, réessayez dans un instant."]) end
        return
    end
    if tab then self.tab = TAB_ALIAS[tab] or "price" end
    if not self.docked and MP.ahOpen and MP.settings.dockInAH and MP.AHBar and MP.AHBar.Activate
        and MP.AHBar:Activate() then
        return
    end
    if self.frame:IsShown() then
        self:SelectTab(self.tab or "price")
    else
        self.frame:Show()          -- OnShow choisit l'onglet et rafraîchit
    end
end

-- amarrée, la fenêtre se quitte par les onglets de l'HV : /hd la laisse affichée
function UI:Toggle()
    if self.frame and self.frame:IsShown() and not self.docked then
        self.frame:Hide()
    else
        self:Show()
    end
end

-- ouvre l'onglet Prix sur cet objet (id ou lien)
-- bound : objet lié dans les sacs (l'HV n'est alors pas proposé)
function UI:ShowItem(item, bound)
    if not self:Build() then
        if not MP.db then MP:Print(L["Pas encore prêt, réessayez dans un instant."]) end
        return
    end
    if not self:SetItem(item, bound) then
        MP:Print(L["Objet introuvable."])
        return
    end
    self:Show("price")
end

-- onglet Sacs : construit à la première ouverture
function UI:EnsureDE()
    if self.deList or self.deMissing then return end
    local p = self.panes.de
    if MP.DEPanel and MP.DEPanel.CreateBagList then
        local list = MP.DEPanel:CreateBagList(p)
        if list and list.frame then
            list.frame:ClearAllPoints()
            list.frame:SetAllPoints(p)
            list.frame:Show()
        end
        self.deList = list
    else
        local miss = Kit.Text(p, 11, 0.5, 0.5, 0.5)
        miss:SetPoint("TOPLEFT", 4, -4)
        miss:SetText(L["Module de désenchantement indisponible."])
        self.deMissing = true
    end
end

---------------------------------------------------------------------------
-- Onglet Prix : liste (style Auctionator, lignes recyclées)
---------------------------------------------------------------------------
-- une ligne : icône du jeu (infobulle), nom, âge du prix s'il n'est plus du jour, colonnes chiffrées
function UI:NewRow(i)
    local body = self.listBody
    local row = CreateFrame("Button", nil, body)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -(i - 1) * ROW_H)
    row:RegisterForClicks("LeftButtonUp")
    local icon = Kit.Icon(row, 16, "Button", true)
    icon:SetPoint("LEFT", 4, 0)
    icon:SetScript("OnEnter", function() if row.id then ShowItemTip(icon, row.id, row.link) end end)
    icon:SetScript("OnLeave", GameTooltip_Hide)
    icon:SetScript("OnClick", function() UI:RowClick(row) end)
    row.icon = icon

    row.cols = {}
    local x = GAP - 3
    for c = #COLS, 1, -1 do
        local col, cell = COLS[c]
        if col.money then
            cell = Kit.Money(row, 12)
        else
            cell = Kit.Text(row, 12, C.ink[1], C.ink[2], C.ink[3])
            cell:SetJustifyH("RIGHT")
        end
        cell:SetPoint("RIGHT", row, "RIGHT", -x, 0)
        row.cols[col.key] = cell
        x = x + col.w - 1
    end
    row.age = Kit.Text(row, 10)
    row.age:SetPoint("RIGHT", row, "RIGHT", -x, 0)
    row.age:SetJustifyH("RIGHT")
    row.name = Kit.Text(row, 12)
    row.name:SetPoint("LEFT", row, "LEFT", NAME_X, 0)
    row.name:SetPoint("RIGHT", row.age, "LEFT", -3, 0)
    row:SetScript("OnClick", function(s) UI:RowClick(s) end)
    row.sel = Kit.RowLights(row)
    row.stripe = Kit.Stripe(row)
    return row
end

function UI:RowClick(row)
    if not row.id then return end
    if IsModifiedClick and IsModifiedClick("CHATLINK") and row.link and ChatEdit_InsertLink then
        ChatEdit_InsertLink(row.link)
        return
    end
    self:SelectItem(row.id)
end

-- nombre de lignes selon la hauteur disponible (fenêtre libre ou amarrée)
function UI:LayoutRows()
    local body = self.listBody
    if not body or not self.rows then return end     -- appelé par OnSizeChanged, peut-être en pleine construction
    local h = body:GetHeight() or 0
    if h < ROW_H then return end
    local n = math.max(1, math.min(MAX_ROWS, math.floor(h / ROW_H)))
    for i = #self.rows + 1, n do self.rows[i] = self:NewRow(i) end
    if n ~= self.visibleRows then
        self.visibleRows = n
        self:UpdateList()
    end
end

-- colonne Qté : objets en vente, ou nombre d'annonces
function UI:SyncQtyColumn()
    local h = self.headers.qty
    local sel = UISet().showSel and true or false
    h.key = sel and "sel" or "qty"
    h.title = sel and L["Ann."] or L["Qté"]
end

-- tri : valeurs déjà en cache (Stats:Summary)
local SORT_VAL = {
    name = function(d) return d.lname end,
    min = function(d) return d.sum and d.sum.min end,
    med = function(d) return d.sum and d.sum.med end,
    chg7 = function(d) return d.sum and d.sum.chg7 end,
    qty = function(d) return d.sum and d.sum.qty end,
    sel = function(d) return d.sum and d.sum.sel end,
    age = function(d) return d.sum and d.sum.age end,
}

function UI:SortData()
    local key = UISet().sortKey
    local get = key and SORT_VAL[key]
    if not get then return end            -- ordre de la recherche
    local desc = UISet().sortDesc and true or false
    table.sort(self.data, function(a, b)
        local va, vb = get(a), get(b)
        if va == nil or vb == nil then
            if va == nil and vb == nil then return a.order < b.order end
            return vb == nil              -- sans valeur : toujours en bas
        end
        if va == vb then return a.order < b.order end
        if desc then return va > vb end
        return va < vb
    end)
end

function UI:SetSort(key, keepDir)
    local s = UISet()
    if s.sortKey == key and not keepDir then
        s.sortDesc = not s.sortDesc
    else
        s.sortKey = key
        s.sortDesc = DESC_FIRST[key] and true or false
    end
    self:SortData()
    self.listOffset = 0
    self:UpdateList()
end

-- en-têtes : flèche dorée du jeu sur la colonne triée
function UI:PaintHeaders()
    local sk, sd = UISet().sortKey, UISet().sortDesc
    for _, b in pairs(self.headers) do
        local title, on = b.title, b.key == sk
        if b.key == "name" and sk == "age" then title, on = title .. " (" .. L["Âge"] .. ")", true end
        b.label:SetText(title)
        b.label:SetTextColor(1, 1, 1)
        b.arrow(on and (sd and "down" or "up") or nil)
    end
end

-- keepOffset : garder la position de défilement (rafraîchissement) ; sinon retour en haut (nouvelle recherche)
function UI:RunSearch(keepOffset)
    local text = self.searchBox and self.searchBox:GetText() or ""
    local ids = (MP.DB and MP.DB.Search) and MP.DB:Search(text, SEARCH_MAX) or {}
    local summary = MP.Stats and MP.Stats.Summary
    local data = {}
    for i, id in ipairs(ids) do
        local name, q, icon, link, cached = ItemBasics(id)
        data[i] = {
            id = id, name = name, lname = string.lower(name), q = q, icon = icon, link = link, cached = cached,
            sum = summary and MP.Stats:Summary(tostring(id)) or nil, order = i,
        }
    end
    self.data = data
    self:SortData()
    if not keepOffset then self.listOffset = 0 end
    self:UpdateList()
end

function UI:ScrollList(delta)
    self.listOffset = (self.listOffset or 0) + (delta or 0)
    self:UpdateList()
end

function UI:UpdateList()
    if not self.rows or not self.scrollBar or not self.headers then return end
    local data = self.data or {}
    local total = #data
    local n = self.visibleRows or 0
    local maxOff = math.max(0, total - n)
    local off = math.max(0, math.min(self.listOffset or 0, maxOff))
    self.listOffset = off
    self.updatingList = true
    self.scrollBar:SetMinMaxValues(0, maxOff)
    self.scrollBar:SetValue(off)
    self.updatingList = false
    self.scrollBar:SetActive(maxOff > 0)
    self:PaintHeaders()
    local showSel = UISet().showSel and true or false
    for i = 1, #self.rows do
        local row = self.rows[i]
        local d = (i <= n) and data[off + i] or nil
        if d then
            if not d.cached then
                local name, q, icon, link, cached = ItemBasics(d.id)
                d.name, d.q, d.icon, d.link, d.cached = name, q, icon, link, cached
                d.lname = string.lower(name)
            end
            row.id, row.link = d.id, d.link
            row.icon:SetItem(d.icon, d.q)
            row.name:SetText(d.name)
            row.name:SetTextColor(QualityRGB(d.q))
            local s = d.sum
            row.cols.min:SetMoney(s and s.min)
            row.cols.med:SetMoney(s and s.med)
            row.stripe(off + i)
            row.cols.chg7:SetText(s and s.chg7 and Pct(s.chg7) or "")
            local count
            if s then if showSel then count = s.sel else count = s.qty end end
            row.cols.qty:SetText(count and MP.FormatCount(count) or "")
            local age = s and s.age
            if age and age > 1 then
                row.age:SetText(string.format(L["%d j"], age))
                row.age:SetTextColor(FreshRGB(LevelFromAge(age)))
            else
                row.age:SetText("")
            end
            row.sel:SetShown(d.id == self.itemID)
            row:Show()
        else
            row.id, row.link = nil, nil
            row:Hide()
        end
    end
    self.countText:SetText(total > 0 and string.format(L["%d objets"], total) or "")
    if total == 0 then
        local searching = self.searchBox:GetText() ~= "" and MP.DB and MP.DB.Count and MP.DB:Count() > 0
        self.emptyText:SetText(searching and L["Aucun objet de ce nom. Essaie un mot plus court."]
            or L["Aucun objet. Ouvrez l'HV et lancez un scan complet."])
    end
    self.emptyText:SetShown(total == 0)
end

---------------------------------------------------------------------------
-- Onglet Prix : fiche de l'objet
---------------------------------------------------------------------------
-- choisit l'objet (sans rafraîchir) ; un lien d'équipement à suffixe prend sa variante si elle a des données
function UI:SetItem(item, bound)
    local id = MP.ItemIDFromLink(item)
    if not id then return false end
    self.itemID = id
    self.itemKey = tostring(id)
    self.itemBound = bound and true or false
    self.itemVariant = false
    self.itemLink = nil
    if type(item) == "string" and item:find("item:", 1, true) then
        self.itemLink = item
        if MP.DB and MP.DB.KeyFromLink and MP.DB.GetLatest then
            local _, variant = MP.DB:KeyFromLink(item)
            if variant and MP.DB:GetLatest(variant) then
                self.itemKey = variant
                self.itemVariant = true
            end
        end
    end
    UISet().lastItem = id
    return true
end

function UI:SelectItem(item)
    if not self:SetItem(item) then return end
    self:UpdateList()
    self:UpdateItem()
end

-- tous les chiffres de l'objet affiché, dans une infobulle
function UI:ShowStats(owner)
    local key = self.itemKey
    local sum = key and MP.Stats and MP.Stats.Summary and MP.Stats:Summary(key)
    if not sum then return end
    local maS = (MP.settings and MP.settings.maShort) or 3
    local maL = (MP.settings and MP.settings.maLong) or 14
    local tip = GameTooltip
    tip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    tip:SetText(self.itemName:GetText() or "", 1, 1, 1)
    local function line(label, text) tip:AddDoubleLine(label, text, C.mut[1], C.mut[2], C.mut[3], 1, 1, 1) end
    line(L["Min"], MP.FormatMoney(sum.min))
    line(L["Médiane"], MP.FormatMoney(sum.med))
    line(L["Moyenne"], MP.FormatMoney(sum.avg))
    line(string.format(L["MM %d j"], maS), MP.FormatMoney(sum.maShort))
    line(string.format(L["MM %d j"], maL), MP.FormatMoney(sum.maLong))
    line(L["En vente"], MP.FormatCount(sum.qty))
    line(L["Annonces"], MP.FormatCount(sum.sel))
    line(string.format(L["%d j"], 1), Pct(sum.chg1))
    line(string.format(L["%d j"], 7), Pct(sum.chg7))
    line(string.format(L["%d j"], 30), Pct(sum.chg30))
    line(L["Tendance"], (sum.trend == "up" and L["En hausse"]) or (sum.trend == "down" and L["En baisse"]) or L["Stable"])
    local level, age = ItemFreshness(self.itemVariant and self.itemLink or key, sum)
    tip:AddLine(FreshText(level, age), FreshRGB(level))
    tip:Show()
end

local SAY = { ah = "Vends-le à l'hôtel des ventes", de = "Désenchante-le", vendor = "Vends-le au marchand" }
local THAN = {
    ah = "Tu gagnes %s de plus qu'à l'hôtel des ventes.",
    de = "Tu gagnes %s de plus qu'en le désenchantant.",
    vendor = "Tu gagnes %s de plus que chez le marchand.",
}

-- la phrase de la fiche : titre, puis raison
local function Verdict(cmp, info)
    if not info then return L["Chargement..."], "" end
    local noMat = cmp.disenchantable and not cmp.de      -- désenchantable, mais matériaux sans prix : on ne tranche pas
    if not cmp.best then
        if noMat then return L["Aucun prix connu"], L["Il se désenchante, mais ses matériaux n'ont pas encore de prix."] end
        if cmp.bound then return L["Rien à en tirer"], L["L'objet est lié, sans valeur chez le marchand."] end
        return L["Aucun prix connu"], L["Lance un scan complet à l'hôtel des ventes."]
    end
    local title = L[SAY[cmp.best]]
    if cmp.smallGap then return title, L["Les autres choix rapportent trop peu de plus."] end
    if cmp.second and cmp.gain then
        if cmp.gain <= 0 then return title, L["Les choix se valent."] end
        local approx = cmp.approx and (cmp.best == "de" or cmp.second == "de")
        return title, string.format(L[THAN[cmp.second]], (approx and "~" or "") .. MP.FormatMoney(cmp.gain, true))
    end
    if noMat then return title, L["Sans compter le désenchantement : matériaux sans prix."] end
    if cmp.noData then return title, L["Aucun prix d'hôtel des ventes pour comparer."] end
    return title, L["C'est le seul moyen d'en tirer de l'argent."]
end

-- noDE = ne pas toucher aux matériaux (changement de période)
function UI:UpdateItem(noDE)
    if not self.itemName then return end
    local days = UISet().days
    if days ~= 7 and days ~= 30 and days ~= 90 then days = 30 end
    for d, b in pairs(self.rangeButtons) do Kit.SetActive(b, d == days) end

    local id = self.itemID
    if not id then
        self.itemIcon:Hide()
        self.itemName:SetText("")
        self.itemSub:SetText("")
        self.sayTitle:SetText("")
        self.sayText:SetText(L["Choisissez un objet dans la liste."])
        self.trendText:SetText("")
        self.warn:Hide()
        self.graph:Clear()
        self:LayoutCard()
        return
    end

    local DE = MP.DE
    local name, q, icon, link = ItemBasics(id)
    if not self.itemLink then self.itemLink = link end
    self.itemIcon:SetItem(icon, q)
    self.itemIcon:Show()
    self.itemName:SetText(name)
    self.itemName:SetTextColor(QualityRGB(q))
    local width = self.card:GetWidth() or 366
    if width < 100 then width = 366 end
    Kit.FitText(self.itemName, width - 44, 13, 10)

    local key = self.itemKey or tostring(id)
    local sum = MP.Stats and MP.Stats.Summary and MP.Stats:Summary(key)
    local level = ItemFreshness(self.itemVariant and self.itemLink or key, sum)

    -- « 34 en vente, 6 annonces, prix du jour »
    local parts = {}
    if self.itemVariant then parts[1] = L["variante"] end
    if sum then
        parts[#parts + 1] = string.format(L["%s en vente"], MP.FormatCount(sum.qty))
        parts[#parts + 1] = sum.sel == 1 and L["1 annonce"] or string.format(L["%s annonces"], MP.FormatCount(sum.sel))
        if sum.age and sum.age > 0 then
            parts[#parts + 1] = "|cff" .. FreshHex(level) .. string.format(L["prix vu il y a %d j"], sum.age) .. "|r"
        else
            parts[#parts + 1] = L["prix du jour"]
        end
    else
        parts[#parts + 1] = level == "old" and L["prix d'Auctionator, âge inconnu"]
            or L["Aucune donnée de prix pour cet objet sur ce royaume."]
    end
    self.itemSub:SetText(table.concat(parts, ", "))

    local item = self.itemLink or id
    local cmp = DE:Compare(item, self.itemBound)
    local title, why = Verdict(cmp, DE:ItemInfo(item))
    self.sayTitle:SetText(title)
    Kit.FitText(self.sayTitle, width, 15, 11)
    self.sayText:SetText(why)

    -- avertissement le plus grave ; les autres dans l'infobulle
    local notes = DE:Notices(cmp)
    if cmp.disenchantable and not cmp.de then
        notes[#notes + 1] = { L["! Prix des matériaux inconnus : scanne l'HV"], "old" }
    end
    self.warn.notes = notes
    if notes[1] then
        local more = #notes > 1 and ("  (+" .. (#notes - 1) .. ")") or ""
        self.warn.text:SetText("|cff" .. FreshHex(notes[1][2]) .. notes[1][1] .. more .. "|r")
    end
    self.warn:SetShown(notes[1] ~= nil)

    self.trendText:SetText(sum and sum.chg7 and string.format(L["%s en 7 jours"], Pct(sum.chg7)) or "")

    if self.mats then
        if self.matsItem ~= item then
            self.matsItem = item
            self.mats:SetItem(item)
        elseif not noDE then
            self.mats:Rerender()
        end
    end
    self:LayoutCard()
    self.graph:SetData(self:GraphData(cmp, sum, key, days))
    -- autre objet : le remplissage monte, puis la phrase et la courbe apparaissent
    if self.revealed ~= key and self.card:IsVisible() then
        self.revealed = key
        self.graph:Reveal()
        local say, txt = self.sayTitle, self.sayText
        Kit.Tween(self.card, "say", 0.35, function(p)
            local a = math.max(0, (p - 0.3) / 0.7)
            say:SetAlpha(a)
            txt:SetAlpha(a)
        end, "NONE")
    end
end

-- données du graphique : les trois valeurs, et le prix net de l'HV jour par jour
function UI:GraphData(cmp, sum, key, days)
    local d = {
        values = { ah = cmp.ahNet, de = cmp.de, vendor = cmp.vendor }, best = cmp.best, approx = cmp.approx,
        n = days, net = {}, labels = {}, rows = {},
    }
    local ser = sum and not cmp.bound and MP.Stats.Series and MP.Stats:Series(key, days)
    if not ser then return d end
    local cut = tonumber(MP.settings and MP.settings.ahCut) or 0.05
    if cut < 0 or cut >= 1 then cut = 0.05 end
    local maL = (MP.settings and MP.settings.maLong) or 14
    local maName = string.format(L["MM %d j"], maL)
    local ink, mut = { 1, 1, 1 }, C.mut
    for i = 1, days do
        d.labels[i] = DayLabel(ser.days[i])
        local rows = {}
        local low = ser.min[i]
        if low then
            d.net[i] = low * (1 - cut)
            rows[1] = { L["HV, après taxe"], MP.FormatMoney(d.net[i]), C.brass }
            rows[2] = { L["Min"], MP.FormatMoney(low), ink }
            rows[3] = { L["Médiane"], MP.FormatMoney(ser.med[i]), ink }
            rows[4] = { L["Moyenne"], MP.FormatMoney(ser.avg[i]), ink }
            rows[5] = { L["En vente"], MP.FormatCount(ser.qty[i]), mut }
            rows[6] = { L["Annonces"], MP.FormatCount(ser.sel[i]), mut }
        end
        if ser.maLong[i] then rows[#rows + 1] = { maName, MP.FormatMoney(ser.maLong[i]), mut } end
        if #rows == 0 then rows[1] = { L["Aucun scan ce jour-là"], "", mut } end
        d.rows[i] = rows
    end
    return d
end

---------------------------------------------------------------------------
-- Onglet Options
---------------------------------------------------------------------------
-- touche, choix rapide et cases dépendantes
function UI:UpdateTipOptions()
    if not self.checks then return end
    local s = MP.settings
    local key = self.keyButtons[s.tipKey] and s.tipKey or "always"
    for code, b in pairs(self.keyButtons) do Kit.SetActive(b, code == key) end
    local preset = tipPreset()
    for code, b in pairs(self.presetButtons) do Kit.SetActive(b, code == preset) end
    for k, parent in pairs(self.tipParents) do
        local on = s[parent] and true or false
        self.checks[k]:SetEnabled(on)
        self.checks[k]:SetAlpha(on and 1 or 0.4)
    end
end

function UI:UpdateOptions()
    if not self.checks then return end
    local s = MP.settings
    for key, c in pairs(self.checks) do
        if key == "minimap" then
            c:SetChecked(not (s.minimap and s.minimap.hide))
        else
            c:SetChecked(s[key] and true or false)
        end
    end
    self:UpdateTipOptions()
    for key, box in pairs(self.numBoxes or {}) do
        if not box:HasFocus() then box:SetText(tostring(math.floor((tonumber(s[key]) or 0) / box.unit))) end
    end
    local lang = s.lang
    if lang ~= "fr" and lang ~= "en" then lang = "auto" end
    for code, b in pairs(self.langButtons) do Kit.SetActive(b, code == lang) end
    local count = (MP.DB and MP.DB.Count) and MP.DB:Count() or 0
    self.optInfo:SetText(string.format(L["Royaume : %s"], tostring(MP.realmKey or "?")) .. "\n"
        .. string.format(L["Objets suivis : %s"], fmtNum(count)) .. "\n"
        .. LastScanText())
end

function UI:ConfirmReset()
    if not (StaticPopupDialogs and StaticPopup_Show) then
        MP:Print(L["Confirmation impossible : tapez /reload puis réessayez."])
        return
    end
    StaticPopupDialogs.HAMMERDUST_RESET = {
        text = string.format(L["Effacer toutes les données de prix de %s ?"], tostring(MP.realmKey or "?")),
        button1 = YES or "OK",
        button2 = NO or CANCEL or "Cancel",
        OnAccept = function() UI:DoReset() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    StaticPopup_Show("HAMMERDUST_RESET")
end

function UI:DoReset()
    if not (MP.DB and MP.DB.Reset) then return end
    MP.DB:Reset()          -- tire déjà DB_UPDATED
    MP:Print(L["Données de %s effacées."], tostring(MP.realmKey or "?"))
end

---------------------------------------------------------------------------
-- Pied de fenêtre
---------------------------------------------------------------------------
function UI:RefreshFooter()
    if not IsShown() or not self.footText then return end
    local text, label, enabled, prog, action, kind = self:ScanState()
    -- rappel de scan : la barre au-dessus de l'HV est cachée quand notre onglet est ouvert
    local bar = MP.AHBar
    if kind == "idle" and bar and bar.remind and bar.ReminderText then text = "|cffff9933" .. bar.ReminderText(bar.remindAge) .. "|r" end
    self.footText:SetText(text)
    local ink = kind == "running" and C.ink or C.mut
    self.footText:SetTextColor(ink[1], ink[2], ink[3])
    self.scanBtn:SetLabel(label)
    self.scanBtn:SetEnabled(enabled)
    if action == "cancel" then
        self.footBar:Show()
        self.footBar:SetValue(prog or 0)
    elseif not self.finishing then
        self.footBar:Hide()
        self.footBar:SetValue(0)
    end
end

---------------------------------------------------------------------------
-- Messages et événements
---------------------------------------------------------------------------
MP:On("DB_UPDATED", function()
    if not IsShown() then return end         -- rafraîchi à la prochaine ouverture (OnShow)
    if UI.tab == "price" then
        UI:RunSearch(true)
        UI:UpdateItem()
    elseif UI.tab == "options" then
        UI:UpdateOptions()
    elseif UI.tab == "de" and UI.deList and UI.deList.Refresh then
        UI.deList:Refresh()
    end
end)

-- HV ouvert / fermé : pied + bouton « Scanner » de la fiche
local function ahChanged()
    if not IsShown() then return end
    UI:RefreshFooter()
    if UI.tab == "price" then UI:UpdateItem(true) end
end
MP:On("AH_OPEN", ahChanged)
MP:On("AH_CLOSED", function() if not UI.docked then ahChanged() end end)

MP:On("READY", function()
    UI.tab = TAB_ALIAS[UISet().tab or ""] or "price"
    -- noms / icônes arrivés du serveur : seulement si c'est l'objet affiché ou une ligne visible ;
    -- un seul redessin par 0,3 s
    local needList, needItem = false, false
    MP:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, itemID)
        if not IsShown() or UI.tab ~= "price" then return end
        itemID = tonumber(itemID)
        if not itemID then return end
        local hit = false
        if itemID == UI.itemID then needItem, hit = true, true end
        for _, row in ipairs(UI.rows or {}) do
            if row.id == itemID and row:IsShown() then
                needList, hit = true, true
                break
            end
        end
        if not hit then return end
        Later("iteminfo", 0.3, function()
            local doList, doItem = needList, needItem
            needList, needItem = false, false
            if not IsShown() or UI.tab ~= "price" then return end
            if doList then UI:UpdateList() end
            if doItem then UI:UpdateItem(true) end
        end)
    end)
end)
