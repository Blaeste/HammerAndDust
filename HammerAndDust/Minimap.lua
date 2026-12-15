-- Hammer & Dust : bouton rond autour de la minicarte (modèle RateMe / DoIGetScammed).
-- Enfant de Minimap, nom global HammerAndDustMinimapButton (repéré par MiniDock).
-- Clic gauche = fenêtre, clic droit = options, glisser = déplacer.
local ADDON, MP = ...
local L = MP.L

local M = {}
MP.Minimap = M

local ICON = "Interface\\AddOns\\HammerAndDust\\Logo"   -- logo carré (infobulle, options)
local ICON_ROUND = ICON .. "Round"   -- 1.4.10 : LogoRound.tga, le même en rond pour le bouton de la minicarte

local function Settings()
    local s = MP.settings
    if type(s.minimap) ~= "table" then s.minimap = { hide = false, angle = 215 } end
    return s.minimap
end

local function Position(b)
    local angle = math.rad(tonumber(Settings().angle) or 215)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 10
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function M:Create()
    if self.button then return end
    local b = CreateFrame("Button", "HammerAndDustMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON_ROUND)
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 5, -5)
    b.icon = icon

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, btn)
        if not MP.UI then return end
        if btn == "RightButton" then MP.UI:Show("options") else MP.UI:Toggle() end
    end)

    b:SetScript("OnDragStart", function(s)
        s:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            if not mx then return end
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            cx, cy = cx / scale, cy / scale
            Settings().angle = math.deg(math.atan2(cy - my, cx - mx))
            Position(s)
        end)
    end)
    b:SetScript("OnDragStop", function(s) s:SetScript("OnUpdate", nil) end)

    b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_LEFT")
        GameTooltip:AddLine("|T" .. ICON .. ":16|t Hammer & Dust")
        GameTooltip:AddLine(L["Clic gauche : ouvrir/fermer la fenêtre"], 1, 1, 1)
        GameTooltip:AddLine(L["Clic droit : options"], 1, 1, 1)
        GameTooltip:AddLine(L["Glisser : déplacer le bouton"], 0.7, 0.7, 0.7)
        local count = (MP.DB and MP.DB.Count) and MP.DB:Count() or 0
        local last = MP.realm and MP.realm.lastScan or 0
        local ago = (MP.UI and MP.UI.Ago) and MP.UI.Ago(last) or tostring(last)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["Objets suivis : %s"], tostring(count)), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(string.format(L["Dernier scan : %s"], ago), 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.button = b
end

-- appelée au READY et quand l'option « minicarte » change
function M:Update()
    if not MP.settings then return end
    self:Create()
    if Settings().hide then
        self.button:Hide()
    else
        Position(self.button)
        self.button:Show()
    end
end

------------------------------------------------------------------------
-- 1.1.5 : entrée dans Options > AddOns du jeu, avec un bouton qui ouvre nos options
------------------------------------------------------------------------
local function RegisterSettingsPanel()
    local Settings = _G.Settings   -- (la fonction locale Settings() plus haut masque la globale)
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    panel:Hide()
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ICON)
    logo:SetSize(48, 48)
    logo:SetPoint("TOPLEFT", 16, -16)
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("LEFT", logo, "RIGHT", 10, 6)
    title:SetText("Hammer & Dust " .. tostring(MP.version))
    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText(L["Les réglages sont dans la fenêtre Hammer & Dust."])
    local btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btn:SetSize(220, 24)
    btn:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -16)
    btn:SetText(L["Ouvrir les options Hammer & Dust"])
    btn:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then HideUIPanel(SettingsPanel) end
        if MP.UI then MP.UI:Show("options") end
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Hammer & Dust")
    Settings.RegisterAddOnCategory(category)
end

MP:On("READY", function()
    M:Update()
    RegisterSettingsPanel()
end)
