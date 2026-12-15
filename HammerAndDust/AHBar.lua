-- Hammer & Dust : intégration à l'hôtel des ventes.
-- 1) Onglet « Hammer & Dust » en bas d'AuctionHouseFrame (comme Auctionator, implémentation à nous) : notre propre bouton,
--    ANCRÉ à droite du dernier onglet. Son modèle (parentArray) l'ajoute lui-même à AuctionHouseFrame.Tabs : le jeu a déjà
--    figé son nombre d'onglets, c'est sans effet pour lui. Aucune méthode Blizzard remplacée (seulement hooksecurefunc). Clic -> SetDisplayMode({}) puis HammerAndDustFrame amarrée dans la zone de contenu.
-- 2) Petite barre HammerAndDustAHBar au-dessus de l'HV : scan complet, progression, état, rappel quand les données sont vieilles.
-- Tout est créé au premier AH_OPEN (AuctionHouseFrame est chargé à la demande).
local ADDON, MP = ...
local L = MP.L
local Kit = MP.UIKit

local Bar = {}
MP.AHBar = Bar

local BAR_W, BAR_H = 480, 26
local MAX_TRIES = 10            -- le cadre de l'HV peut apparaître une image après l'événement
local TAB_TEMPLATE = "AuctionHouseFrameDisplayModeTabTemplate"
-- même écart que les onglets du jeu (client moderne et Forever : 3 ; classique : -14)
local TAB_OFFSET = (not MP.IsForever and WOW_PROJECT_ID and WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE) and -14 or 3

local function AHFrame()
    return _G.AuctionHouseFrame or _G.AuctionFrame
end

local function HasTemplate(name)
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo then return C_XMLUtil.GetTemplateInfo(name) ~= nil end
    return false
end

-- dernier onglet à droite : ceux du jeu, puis ceux d'Auctionator (LibAHTab) s'il est chargé (lecture seule)
local function LastTab()
    local ah = _G.AuctionHouseFrame
    local last
    -- l'onglet juste AVANT le nôtre (le nôtre est dans la liste ; un addon arrivé après a pu s'ancrer sur nous)
    for _, t in ipairs(ah and type(ah.Tabs) == "table" and ah.Tabs or {}) do
        if t == Bar.tab then break end
        last = t
    end
    local lib = LibStub and LibStub("LibAHTab-1-0", true)
    local st = lib and lib.internalState
    if st and type(st.Tabs) == "table" and #st.Tabs > 0 then last = st.Tabs[#st.Tabs] end
    return last
end

---------------------------------------------------------------------------
-- Onglet dans l'HV
---------------------------------------------------------------------------
function Bar:CreateTab()
    if self.tab then return true end
    local ah = _G.AuctionHouseFrame
    if not (ah and ah.SetDisplayMode and type(ah.Tabs) == "table" and #ah.Tabs > 0) then return false end
    local tab
    if HasTemplate(TAB_TEMPLATE) then
        -- nommé : certains modèles d'onglet retrouvent leurs textures par $parent
        tab = CreateFrame("Button", "HammerAndDustAHTab", ah, TAB_TEMPLATE)
        tab:SetText("Hammer & Dust")
        if PanelTemplates_TabResize then PanelTemplates_TabResize(tab, 20, nil, 70) end
        if PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end
        self.templated = true
    else
        tab = Kit.Button(ah, "Hammer & Dust", nil, 22)
        self.templated = false
    end
    tab:SetScript("OnClick", function() Bar:Activate() end)
    self.tab = tab
    self:AnchorTab()
    -- un autre mode choisi (onglet du jeu, d'Auctionator, ...) -> on se retire
    hooksecurefunc(ah, "SetDisplayMode", function()
        if not Bar.selecting then Bar:Deactivate() end
    end)
    return true
end

function Bar:AnchorTab()
    local tab = self.tab
    if not tab then return end
    local last = LastTab()
    if not last or last == tab then return end
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", last, "TOPRIGHT", self.templated and TAB_OFFSET or 3, 0)
end

-- notre logo posé sur le portrait de l'HV tant que notre onglet est ouvert : image à nous, dans le même rond et juste
-- au-dessus ; celle du jeu n'est jamais modifiée, elle réapparaît quand la nôtre se cache
function Bar:ShowLogo(on)
    local t = self.logo
    if not t and on then
        local ah = _G.AuctionHouseFrame
        local p = ah and (ah.PortraitContainer and ah.PortraitContainer.portrait or ah.portrait)
        if not (p and p.GetDrawLayer and p.GetParent) then return end
        local layer, sub = p:GetDrawLayer()
        t = p:GetParent():CreateTexture(nil, layer or "ARTWORK", nil, math.min(7, (sub or 0) + 1))
        t:SetAllPoints(p)
        t:SetTexture(Kit.LOGO)
        self.logo = t
    end
    if t then t:SetShown(on and true or false) end
end

function Bar:SetTabSelected(on)
    MP.SafeCall(self.ShowLogo, self, on)
    local tab = self.tab
    if not tab then return end
    if self.templated then
        if on and PanelTemplates_SelectTab then PanelTemplates_SelectTab(tab)
        elseif not on and PanelTemplates_DeselectTab then PanelTemplates_DeselectTab(tab) end
    else
        Kit.SetActive(tab, on)
    end
end

-- sélectionne notre onglet : construit et amarre HammerAndDustFrame D'ABORD, ne vide le contenu du jeu qu'ensuite ;
-- si la fenêtre ne se construit pas, on ne vide rien et on revient sur « Acheter ». Renvoie true si amarrée.
function Bar:Activate()
    local ah = _G.AuctionHouseFrame
    if not (MP.ahOpen and ah and MP.UI and MP.UI.Dock and MP.UI.Build) then return false end
    if not self.tab and not self:CreateTab() then return false end
    if not MP.UI:Build() or not MP.UI:Dock(ah) then
        self:Revert(ah)
        return false
    end
    if ah.SetDisplayMode then
        self.selecting = true
        -- onglets d'Auctionator et consorts (LibAHTab) : ils ne se retirent que devant un vrai mode du jeu, pas devant {}
        local buy = LibStub and LibStub("LibAHTab-1-0", true) and _G.AuctionHouseFrameDisplayMode and _G.AuctionHouseFrameDisplayMode.Buy
        if buy then MP.SafeCall(ah.SetDisplayMode, ah, buy) end
        MP.SafeCall(ah.SetDisplayMode, ah, {})     -- erreur éventuelle SIGNALÉE, le drapeau est toujours remis
        self.selecting = false
    end
    -- visuel seulement : les onglets du jeu ne paraissent plus choisis (comme Auctionator)
    if PanelTemplates_DeselectTab and type(ah.Tabs) == "table" then
        for _, t in ipairs(ah.Tabs) do PanelTemplates_DeselectTab(t) end
    end
    self:SetTabSelected(true)
    -- titre de la fenêtre, comme pour chaque onglet du jeu ; le jeu remet le sien dès qu'on change d'onglet
    if ah.SetTitle then MP.SafeCall(ah.SetTitle, ah, "Hammer & Dust") end
    self.active = true
    self:SyncShown()
    return true
end

-- échec : notre onglet désélectionné, retour au 1er onglet du jeu (« Acheter ») par son propre clic
function Bar:Revert(ah)
    self.active = false
    self:SetTabSelected(false)
    if MP.UI and MP.UI.Undock then MP.UI:Undock() end
    local first = ah and type(ah.Tabs) == "table" and ah.Tabs[1]
    if first and first.Click then first:Click() end
end

-- option « onglet dans l'HV » changée : appliquée tout de suite
function Bar:ApplySetting()
    local on = MP.settings and MP.settings.dockInAH and true or false
    if not on then
        if self.active then
            self:Deactivate()
            local ah = _G.AuctionHouseFrame
            local first = ah and type(ah.Tabs) == "table" and ah.Tabs[1]
            if first and first.Click then first:Click() end      -- l'HV ne reste pas vide
        end
        if self.tab then self.tab:Hide() end
    elseif MP.ahOpen and self:CreateTab() then
        self:AnchorTab()
        self.tab:Show()
    end
end

function Bar:Deactivate()
    if not self.active then return end
    self.active = false
    self:SetTabSelected(false)
    if MP.UI and MP.UI.Undock then MP.UI:Undock() end
    self:SyncShown()
end

---------------------------------------------------------------------------
-- Barre au-dessus de l'HV
---------------------------------------------------------------------------
function Bar:Create()
    if self.frame then return true end
    local ah = AHFrame()
    if not ah then return false end
    local f = CreateFrame("Frame", "HammerAndDustAHBar", UIParent)
    self.frame = f
    f:SetSize(BAR_W, BAR_H)
    f:SetFrameStrata(ah:GetFrameStrata() or "HIGH")
    f:SetClampedToScreen(true)
    f:SetPoint("BOTTOMLEFT", ah, "TOPLEFT", 0, 2)
    f:EnableMouse(true)
    f:Hide()
    Kit.Rock(f, 0.7)
    Kit.Panel(f, "edge")

    local open = Kit.Button(f, "Hammer & Dust", nil, 18)
    open:SetPoint("LEFT", 5, 0)
    open:SetScript("OnClick", function() if MP.UI then MP.UI:Toggle() end end)

    local scanBtn = Kit.Button(f, L["Scan complet"], 120, 18, "red")
    scanBtn:SetPoint("LEFT", open, "RIGHT", 3, 0)
    scanBtn:SetScript("OnClick", function()
        Bar:Flash(false)
        if MP.UI then MP.UI:ScanButtonClick() end
        Bar:Refresh()
    end)
    scanBtn:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Scan complet"], 1, 1, 1)
        GameTooltip:AddLine(L["Lit tout l'hôtel des ventes en une requête (une fois toutes les 15 min)."], 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    scanBtn:HookScript("OnLeave", GameTooltip_Hide)
    self.scanBtn = scanBtn

    -- clignotement doux du bouton (rappel) : voile orange animé en alpha
    local glow = scanBtn:CreateTexture(nil, "OVERLAY")
    glow:SetAllPoints()
    glow:SetBlendMode("ADD")
    if not Kit.AtlasCrop(glow, "options_list_active", 0, 1, 0, 1) then glow:SetColorTexture(1, 0.6, 0.1, 0.45) end
    glow:SetAlpha(0)
    local ag = glow:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    if a.SetFromAlpha then
        a:SetFromAlpha(0)
        a:SetToAlpha(1)
    elseif a.SetChange then
        a:SetChange(1)
    end
    a:SetDuration(0.9)
    self.glowAnim = ag

    local bar = Kit.Progress(f, 13)
    bar:SetPoint("LEFT", scanBtn, "RIGHT", 7, 0)
    bar:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    self.bar = bar
    local over = CreateFrame("Frame", nil, bar)
    over:SetAllPoints()
    local text = Kit.Text(over, 10)
    text:SetPoint("LEFT", 6, 0)
    text:SetPoint("RIGHT", -6, 0)
    self.text = text

    -- compte à rebours (temps restant avant le prochain scan) : seulement barre visible
    f:SetScript("OnShow", function()
        if not Bar.ticker and C_Timer and C_Timer.NewTicker then
            Bar.ticker = C_Timer.NewTicker(5, function() Bar:Refresh() end)
        end
        if Bar.remind then Bar:Flash(true) end        -- la barre revient (autre onglet de l'HV) : le rappel aussi
        Bar:Refresh()
    end)
    f:SetScript("OnHide", function()
        if Bar.ticker then
            Bar.ticker:Cancel()
            Bar.ticker = nil
        end
        Bar:Flash(false)
    end)
    return true
end

function Bar:Flash(on)
    local ag = self.glowAnim
    if not ag then return end
    if on then
        if not ag:IsPlaying() and Kit.AnimOn() then ag:Play() end
    else
        ag:Stop()
    end
end

-- texte du rappel : « Dernier scan il y a 3 j : lance un scan. » / « Aucun scan encore : lance un scan. »
local function ReminderText(age)
    if not age then return L["Aucun scan encore : lance un scan."] end
    local d = (MP.UI and MP.UI.Duration) and MP.UI.Duration(age) or tostring(age)
    return string.format(L["Dernier scan il y a %s : lance un scan."], d)
end

Bar.ReminderText = ReminderText

-- un seul affichage du scan : quand notre onglet est ouvert, son pied suffit et la barre se cache
function Bar:SyncShown()
    if self.frame then self.frame:SetShown(MP.ahOpen and not self.active and true or false) end
end

function Bar:Refresh()
    local f = self.frame
    if not (f and f:IsShown() and MP.UI and MP.UI.ScanState) then return end
    local text, label, enabled, prog, action, kind = MP.UI:ScanState()
    if self.remind and kind == "idle" then
        text = "|cffff9933" .. ReminderText(self.remindAge) .. "|r"
    end
    self.text:SetText(text or "")
    self.scanBtn:SetLabel(label)
    self.scanBtn:SetEnabled(enabled and true or false)
    self.bar:SetValue(action == "cancel" and prog or 0)
end

-- ouverture de l'HV : créer (avec quelques essais si le cadre n'existe pas encore) puis afficher
local function TryShow(try)
    if not MP.ahOpen then return end
    if Bar:Create() then
        Bar:SyncShown()
        if MP.settings and MP.settings.dockInAH then
            Bar:CreateTab()
            Bar:AnchorTab()
            -- les onglets d'Auctionator peuvent arriver un peu après : on se recale
            C_Timer.After(0.5, function() if MP.ahOpen then Bar:AnchorTab() end end)
            -- 1.4.6 : ouvrir directement l'onglet Hammer & Dust sur « Sacs » (après les autres addons)
            if MP.settings.ahOpenBags then
                C_Timer.After(0.6, function()
                    if MP.ahOpen and not Bar.active and Bar:Activate() and MP.UI.SelectTab then
                        MP.UI:SelectTab("de")
                    end
                end)
            end
        end
        if Bar.tab then Bar.tab:SetShown(MP.settings and MP.settings.dockInAH and true or false) end
        if Bar.remind then Bar:Flash(true) end
        Bar:Refresh()
    elseif (try or 0) < MAX_TRIES and C_Timer then
        C_Timer.After(0.2, function() TryShow((try or 0) + 1) end)
    end
end

MP:On("AH_OPEN", function() TryShow(0) end)
MP:On("AH_CLOSED", function()
    Bar:Deactivate()
    Bar.remind, Bar.remindAge = false, nil
    if Bar.frame then Bar.frame:Hide() end
end)

-- rappel (Codeur 1) : données vieilles ou aucun scan -> texte orange + bouton qui clignote
MP:On("SCAN_REMINDER", function(age)
    Bar.remind = true
    Bar.remindAge = tonumber(age)
    if Bar.frame and Bar.frame:IsShown() then Bar:Flash(true) end
    Bar:Refresh()
end)

local function refresh() Bar:Refresh() end
MP:On("SCAN_START", function()
    Bar.remind, Bar.remindAge = false, nil
    Bar:Flash(false)
    Bar:Refresh()
end)
MP:On("SCAN_PROGRESS", refresh)
MP:On("SCAN_DONE", function()
    Bar:Refresh()
    if Bar.frame and Bar.frame:IsShown() then Bar.bar:Burst() end
end)
MP:On("SCAN_FAILED", refresh)
MP:On("DB_UPDATED", refresh)
