-- Hammer & Dust : habillage commun (MP.UIKit), v1.5.1.
-- Toutes les surfaces viennent du jeu : pierre et panneaux de l'hôtel des ventes, cadres bronze de Forever, boutons
-- rouges, onglets, cases, barre d'incantation. Atlas vérifiés dans le client 1.60.1 ; s'il en manque un, repli SOMBRE.
-- Les découpes sont en FRACTIONS de l'image : le client peut donner la version simple ou double résolution.
local ADDON, MP = ...

local Kit = {}
MP.UIKit = Kit

local floor, max, min, sin, ceil, random = math.floor, math.max, math.min, math.sin, math.ceil, math.random

Kit.FONT = "Fonts\\ARIALN.TTF"                -- chiffres et textes
Kit.WHITE = "Interface\\Buttons\\WHITE8X8"
Kit.LOGO = "Interface\\AddOns\\HammerAndDust\\LogoRound128"
Kit.ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"
Kit.CROP = 0.08                                -- rogne le bord des icônes du jeu

-- palette (0-1) : textes du jeu (or, blanc, gris chaud) ; les trois choix restent des accents, jamais des aplats
local function rgb(h)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end
local C = {
    back = rgb("15120f"), well = rgb("0b0a09"), edge = rgb("000000"),
    brass = rgb("ffb92e"), dust = rgb("b06bff"), silver = rgb("c9ced8"),
    gold = { 1, 0.82, 0 }, ink = { 1, 1, 1 }, mut = rgb("a89f93"), off = rgb("6b655d"),
    ok = rgb("4fdc5c"), bad = rgb("ff6655"), old = rgb("ffd23e"),
}
Kit.C = C

-- color = trait, titre et libellé ; top = lueur sous la ligne, mid -> low = corps du remplissage du graphique ; icon = en-tête de pile
Kit.CHOICE = {
    ah = { color = C.brass, top = rgb("d08a12"), mid = rgb("5c390a"), low = rgb("120a02"), icon = "Interface\\Icons\\INV_Misc_Coin_01" },
    de = { color = C.dust, top = rgb("5c229e"), mid = rgb("200b36"), low = rgb("0c0414"), icon = "Interface\\Icons\\INV_Enchant_Disenchant" },
    vendor = { color = C.silver, top = rgb("3d444e"), mid = rgb("1e2126"), low = rgb("0a0b0d"), icon = "Interface\\Icons\\INV_Misc_Bag_10" },
}

local function fill(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or 1) end
Kit.Fill = fill

function Kit.Hex(c)
    return string.format("%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end

-- dégradé vertical (bas -> haut) sur une texture unie
function Kit.Gradient(tex, low, top, a)
    tex:SetTexture(Kit.WHITE)
    if tex.SetGradient and CreateColor then
        tex:SetGradient("VERTICAL", CreateColor(low[1], low[2], low[3], a or 1), CreateColor(top[1], top[2], top[3], a or 1))
    else
        tex:SetVertexColor((low[1] + top[1]) / 2, (low[2] + top[2]) / 2, (low[3] + top[3]) / 2, a or 1)
    end
end

-- lueur : transparente en bas, pleine en haut
function Kit.Fade(tex, c)
    tex:SetTexture(Kit.WHITE)
    if tex.SetGradient and CreateColor then
        tex:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], 0.95))
    else
        tex:SetVertexColor(c[1], c[2], c[3], 0.35)
    end
end

---------------------------------------------------------------------------
-- Animations : sobres, coupées par l'option, et en pause pendant un scan
---------------------------------------------------------------------------
local sparklers = {}
local quiet = false

function Kit.AnimOn()
    return not (MP.settings and MP.settings.animations == false)
end

-- joue fn(0 -> 1) pendant dur secondes sur un AnimationGroup de owner ; fn(1) est TOUJOURS appelé à la fin
-- (option coupée, cadre caché ou animation remplacée par une autre du même nom)
function Kit.Tween(owner, key, dur, fn, smooth)
    owner.kitTweens = owner.kitTweens or {}
    local tw = owner.kitTweens[key]
    if not tw then
        if not owner.CreateAnimationGroup then fn(1); return end
        tw = {}
        owner.kitTweens[key] = tw
        tw.group = owner:CreateAnimationGroup()
        tw.anim = tw.group:CreateAnimation("Animation")
        function tw.finish()
            local f = tw.fn
            tw.fn = nil
            if f then f(1) end
        end
        tw.group:SetScript("OnUpdate", function()
            if tw.fn then tw.fn(min(1, max(0, tw.anim:GetSmoothProgress() or 1))) end
        end)
        tw.group:SetScript("OnFinished", tw.finish)
        if owner.HookScript then
            owner:HookScript("OnHide", function()
                if not tw.fn then return end
                tw.group:Stop()
                tw.finish()
            end)
        end
    end
    tw.fn = nil
    tw.group:Stop()
    if not Kit.AnimOn() or not owner:IsVisible() then fn(1); return end
    tw.fn = fn
    tw.anim:SetDuration(dur)
    if tw.anim.SetSmoothing then tw.anim:SetSmoothing(smooth or "OUT") end
    fn(0)
    tw.group:Play()
end

-- apparition en fondu d'un cadre ou d'un texte (owner : le cadre qui porte l'animation)
function Kit.FadeIn(owner, key, dur, ...)
    local list = { ... }
    Kit.Tween(owner, key, dur, function(p)
        for i = 1, #list do list[i]:SetAlpha(p) end
    end)
end

-- lueur de survol en fondu ; à appeler APRÈS les SetScript("OnEnter"/"OnLeave") du bouton
function Kit.Glow(b, tex, peak)
    peak = peak or 1
    tex:SetAlpha(0)
    local now = 0
    local function to(v, dur)
        local from = now
        Kit.Tween(b, "glow", dur, function(p)
            now = from + (v - from) * p
            tex:SetAlpha(now)
        end)
    end
    b:HookScript("OnEnter", function() if not b.IsEnabled or b:IsEnabled() then to(peak, 0.1) end end)
    b:HookScript("OnLeave", function() to(0, 0.2) end)
    b:HookScript("OnHide", function() to(0, 0.01) end)
    if b.IsEnabled then b:HookScript("OnDisable", function() to(0, 0.2) end) end     -- un bouton inactif ne reçoit plus OnLeave
end

-- met les étincelles en pause (scan) ou les relance ; appelé aussi quand l'option change
function Kit.SetQuiet(on)
    quiet = on and true or false
    for _, s in ipairs(sparklers) do s:Sync() end
end

---------------------------------------------------------------------------
-- Textes
---------------------------------------------------------------------------
-- texte courant : Arial Narrow, blanc, ombre du jeu, une ligne
function Kit.Text(parent, size, r, g, b, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(Kit.FONT, size or 11, "")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- police des titres du jeu (Friz Quadrata, ou celle de la langue du client)
function Kit.TitleFont()
    local f = GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()
    return f or "Fonts\\FRIZQT__.TTF"
end

-- titre : police du jeu, or du jeu par défaut
function Kit.Title(parent, size, c, layer)
    c = c or C.gold
    local fs = Kit.Text(parent, size, c[1], c[2], c[3], layer)
    fs:SetFont(Kit.TitleFont(), size or 12, "")
    return fs
end

-- largeur du texte ENTIER : GetStringWidth mesure le texte déjà coupé par sa zone
function Kit.TextWidth(fs)
    return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) or 0
end

-- réduit la police (jusqu'à minSize) tant que le texte dépasse width : textes traduits et noms longs
function Kit.FitText(fs, width, size, minSize)
    local font = fs.kitFont or fs:GetFont()
    fs.kitFont = font
    for s = size, minSize or (size - 5), -1 do
        fs:SetFont(font, s, "")
        if Kit.TextWidth(fs) <= width then return s end
    end
    return minSize
end

---------------------------------------------------------------------------
-- Images du jeu
---------------------------------------------------------------------------
-- pose le morceau (x1..x2, y1..y2 en fractions de l'atlas) sur tex ; false si l'atlas n'existe pas
-- images du jeu sans atlas (modèles de l'HV) : { fichier, gauche, droite, haut, bas }
local FILES = {
    ["hd-column"] = { "Interface\\FriendsFrame\\WhoFrame-ColumnTabs", 0, 0.96875, 0, 0.75 },     -- en-têtes de colonnes
    ["hd-square"] = { "Interface\\Buttons\\UI-SquareButton-Up", 0, 1, 0, 1 },                   -- bouton carré doré
}
function Kit.AtlasCrop(tex, name, x1, x2, y1, y2)
    local own = FILES[name]
    if own then
        local w, h = own[3] - own[2], own[5] - own[4]
        tex:SetTexture(own[1])
        tex:SetTexCoord(own[2] + w * x1, own[2] + w * x2, own[4] + h * y1, own[4] + h * y2)
        return true
    end
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
    local file = info and (info.file or info.filename)
    if not (file and info.leftTexCoord and info.rightTexCoord and info.topTexCoord and info.bottomTexCoord) then
        return false
    end
    local l, t = info.leftTexCoord, info.topTexCoord
    local w, h = info.rightTexCoord - l, info.bottomTexCoord - t
    tex:SetTexture(file)
    tex:SetTexCoord(l + w * x1, l + w * x2, t + h * y1, t + h * y2)
    return true
end
local crop = Kit.AtlasCrop

-- groupe de textures manipulées ensemble
local Group = {}
Group.__index = Group
function Group:SetAlpha(a) for i = 1, #self do self[i]:SetAlpha(a) end end
function Group:SetShown(v) for i = 1, #self do self[i]:SetShown(v) end end
function Group:Show() self:SetShown(true) end
function Group:Hide() self:SetShown(false) end
function Group:SetVertexColor(...) for i = 1, #self do self[i]:SetVertexColor(...) end end
function Group:SetDesaturated(v) for i = 1, #self do if self[i].SetDesaturated then self[i]:SetDesaturated(v) end end end
function Group:SetBlendMode(m) for i = 1, #self do self[i]:SetBlendMode(m) end end

-- atlas en 9 morceaux : les coins gardent leur taille, bords et centre s'étirent.
-- s = { atlas = nom, x = {gauche, droite}, y = {haut, bas} (zone utile, fractions), m = marge (fraction de l'atlas, en x),
--       my = marge en y (défaut m), d = marge à l'écran (px), out = débord (px), center = false pour un cadre seul }
function Kit.Nine(frame, s, layer, sub)
    local g = setmetatable({}, Group)
    local x1, x2 = s.x and s.x[1] or 0, s.x and s.x[2] or 1
    local y1, y2 = s.y and s.y[1] or 0, s.y and s.y[2] or 1
    local m, my, d, o = s.m, s.my or s.m, s.d, s.out or 0
    local X, Y = { x1, x1 + m, x2 - m, x2 }, { y1, y1 + my, y2 - my, y2 }
    for row = 1, 3 do
        for col = 1, 3 do
            if not (s.center == false and row == 2 and col == 2) then
                local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
                if not crop(t, s.atlas, X[col], X[col + 1], Y[row], Y[row + 1]) then
                    t:Hide()
                    for i = 1, #g do g[i]:Hide() end
                    return nil
                end
                local function at(c, r)              -- coin (c, r) de la grille : ancre et décalage
                    local px = (c == 1 and -o) or (c == 2 and d - o) or (c == 3 and o - d) or o
                    local py = (r == 1 and o) or (r == 2 and o - d) or (r == 3 and d - o) or -o
                    return (r <= 2 and "TOP" or "BOTTOM") .. (c <= 2 and "LEFT" or "RIGHT"), px, py
                end
                local p, px, py = at(col, row)
                t:SetPoint("TOPLEFT", frame, p, px, py)
                p, px, py = at(col + 1, row + 1)
                t:SetPoint("BOTTOMRIGHT", frame, p, px, py)
                g[#g + 1] = t
            end
        end
    end
    return g
end

-- atlas en 3 morceaux (gauche, milieu étiré, droite) ; parts = { {atlas, x1, x2, largeur}, {atlas, x1, x2}, {atlas, x1, x2, largeur} }
-- y1 > y2 : image retournée ; inset : place laissée vide en haut du cadre
function Kit.Three(frame, parts, layer, sub, o, y1, y2, inset)
    local g = setmetatable({}, Group)
    o = o or 0
    for i = 1, 3 do
        local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        g[i] = t
        local p = parts[i]
        if not crop(t, p[1], p[2], p[3], y1 or 0, y2 or 1) then
            for k = 1, i do g[k]:Hide() end
            return nil
        end
    end
    inset = inset or 0
    g[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, o - inset)
    g[1]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -o, -o)
    g[1]:SetWidth(parts[1][4])
    g[3]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", o, o - inset)
    g[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -o)
    g[3]:SetWidth(parts[3][4])
    g[2]:SetPoint("TOPLEFT", g[1], "TOPRIGHT")
    g[2]:SetPoint("BOTTOMRIGHT", g[3], "BOTTOMLEFT")
    return g
end

-- pierre du jeu, à l'échelle 1 (jamais étirée) ; tint = assombrir (1 = couleur d'origine)
function Kit.Rock(frame, tint, layer, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or -8)
    t:SetAllPoints()
    t:SetTexture(Kit.ROCK)
    tint = tint or 0.85
    t:SetVertexColor(tint, tint, tint, 1)
    local function fit()
        local w, h = frame:GetWidth() or 0, frame:GetHeight() or 0
        t:SetTexCoord(0, min(1, max(0.01, w / 1024)), 0, min(1, max(0.01, h / 1024)))
    end
    frame:HookScript("OnSizeChanged", fit)
    fit()
    return t
end

-- cadre plein de t pixels autour d'une région
function Kit.Border(frame, c, t, layer)
    t = t or 1
    local e = setmetatable({}, Group)
    for i = 1, 4 do e[i] = frame:CreateTexture(nil, layer or "BORDER"); fill(e[i], c or C.edge) end
    e[1]:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -t, 0)
    e[1]:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", t, 0)
    e[1]:SetHeight(t)
    e[2]:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -t, 0)
    e[2]:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", t, 0)
    e[2]:SetHeight(t)
    e[3]:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
    e[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
    e[3]:SetWidth(t)
    e[4]:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
    e[4]:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
    e[4]:SetWidth(t)
    return e
end

-- fine bordure grise en creux des panneaux du jeu (modèle InsetFrame)
local function Inset(frame, layer, sub)
    local g = setmetatable({}, Group)
    local function tex(atlas, w, h)
        local t = frame:CreateTexture(nil, layer, nil, sub)
        g[#g + 1] = t
        if not crop(t, atlas, 0, 1, 0, 1) then return nil end
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        return t
    end
    local tl, tr = tex("UI-Frame-InnerTopLeft", 6, 6), tex("UI-Frame-InnerTopRight", 6, 6)
    local bl, br = tex("UI-Frame-InnerBotLeftCorner", 6, 6), tex("UI-Frame-InnerBotRight", 6, 6)
    local t, b = tex("_UI-Frame-InnerTopTile", nil, 3), tex("_UI-Frame-InnerBotTile", nil, 3)
    local l, r = tex("!UI-Frame-InnerLeftTile", 3), tex("!UI-Frame-InnerRightTile", 3)
    if not (tl and tr and bl and br and t and b and l and r) then
        g:Hide()
        return nil
    end
    tl:SetPoint("TOPLEFT")
    tr:SetPoint("TOPRIGHT")
    bl:SetPoint("BOTTOMLEFT")
    br:SetPoint("BOTTOMRIGHT")
    t:SetPoint("TOPLEFT", tl, "TOPRIGHT")
    t:SetPoint("TOPRIGHT", tr, "TOPLEFT")
    b:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT")
    b:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    l:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    l:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
    r:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT")
    r:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    return g
end

-- panneau intérieur de l'hôtel des ventes (mode nil : fond et bordure ; true : fond seul ; "edge" : bordure seule)
-- bg = fond du jeu : "index" (listes), "sell-left", "sell-right", "categories" (colonne de gauche, plus brune)
function Kit.Panel(frame, mode, bg)
    if mode ~= "edge" then
        local base = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        base:SetAllPoints()
        fill(base, C.well)
        local atlas = "auctionhouse-background-" .. (bg or "index")
        frame.panelBg = Kit.Nine(frame, { atlas = atlas, m = 0.06, my = 0.08, d = 20 }, "BACKGROUND", -7)
    end
    if mode ~= true then
        frame.panelEdge = Inset(frame, "BORDER", 2) or Kit.Border(frame, { 0.30, 0.30, 0.30 }, 1)
    end
    return frame
end

-- case d'en-tête de colonne du jeu (fond sombre, bord gris) posée derrière b
function Kit.HeaderCell(b)
    return Kit.Three(b, { { "hd-column", 0, 0.08, 5 }, { "hd-column", 0.08, 0.935 }, { "hd-column", 0.935, 1, 4 } }, "BACKGROUND")
end

-- flèche de tri du jeu ; a:Set(nil | "up" | "down")
function Kit.SortArrow(b, anchor)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetSize(9, 9)
    t:SetPoint("LEFT", anchor, "RIGHT", 3, 0)
    t:Hide()
    return function(dir)
        t:SetShown(dir ~= nil)
        if dir then crop(t, "auctionhouse-ui-sortarrow", 0, 1, dir == "up" and 1 or 0, dir == "up" and 0 or 1) end
    end
end

-- petit bouton carré doré du jeu avec la flèche ronde (actualiser)
function Kit.Refresh(parent, size)
    local b = CreateFrame("Button", nil, parent)
    size = size or 27
    b:SetSize(size, size)
    local back = b:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    crop(back, "hd-square", 0, 1, 0, 1)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size * 0.55, size * 0.55)
    icon:SetPoint("CENTER")
    if not crop(icon, "ui-refreshbutton", 0, 1, 0, 1) then icon:SetTexture("Interface\\Buttons\\UI-RefreshButton") end
    local hl = b:CreateTexture(nil, "BORDER")
    hl:SetAllPoints()
    crop(hl, "hd-square", 0, 1, 0, 1)
    hl:SetBlendMode("ADD")
    b:SetScript("OnMouseDown", function() icon:SetPoint("CENTER", 1, -1) end)
    b:SetScript("OnMouseUp", function() icon:SetPoint("CENTER", 0, 0) end)
    Kit.Glow(b, hl, 0.7)
    return b
end

-- montant en trois colonnes alignées (or, argent, cuivre), comme les listes de l'HV ; m:SetMoney(nombre ou nil)
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:1:0|t"
local MONEY_STEP = 25
Kit.MONEY_W = 80
function Kit.Money(parent, size)
    local m = CreateFrame("Frame", nil, parent)
    m:SetSize(Kit.MONEY_W, 14)
    local t = {}
    for i = 1, 3 do
        t[i] = Kit.Text(m, size or 12, C.ink[1], C.ink[2], C.ink[3])
        t[i]:SetJustifyH("RIGHT")
        t[i]:SetPoint("RIGHT", m, "RIGHT", -(i - 1) * MONEY_STEP, 0)
    end
    function m:SetMoney(v)
        if not v then
            for i = 1, 3 do t[i]:SetText("") end
            return
        end
        v = floor(v + 0.5)
        if v >= 100000000 then                     -- 10 000 po et plus : un seul nombre, sur toute la colonne
            t[1]:SetText(MP.FormatMoney(v, true))
            t[2]:SetText("")
            t[3]:SetText("")
            return
        end
        t[1]:SetText((v % 100) .. COIN:format("Copper"))
        t[2]:SetText(v >= 100 and (floor(v / 100) % 100) .. COIN:format("Silver") or "")
        t[3]:SetText(v >= 10000 and floor(v / 10000) .. COIN:format("Gold") or "")
    end
    return m
end

-- cadre de fenêtre du jeu (bronze) autour de f ; portrait = rond à gauche pour le logo ; lift = remonte le bandeau
-- positions : celles des fenêtres de Blizzard, vérifiées sur une capture de l'hôtel des ventes
function Kit.WindowFrame(parent, portrait, lift)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local y, S = 16 + (lift or 0), 95
    local ok = true
    local function corner(atlas, p, x, oy, w, h)
        local t = f:CreateTexture(nil, "BORDER", nil, 1)
        ok = crop(t, atlas, 0, 1, 0, 1) and ok
        t:SetSize(w, h)
        t:SetPoint(p, f, p, x, oy)
        return t
    end
    local tl = corner(portrait and "UI-Frame-PortraitMetal-CornerTopLeft" or "UI-Frame-Metal-CornerTopLeft", "TOPLEFT", -13, y, S, S)
    local tr = corner("UI-Frame-Metal-CornerTopRight", "TOPRIGHT", 4, y, S, S)
    local bl = corner("UI-Frame-Metal-CornerBottomLeft", "BOTTOMLEFT", -13, -3, S, 100)
    local br = corner("UI-Frame-Metal-CornerBottomRight", "BOTTOMRIGHT", 4, -3, S, 100)
    local function edge(atlas, p1, a1, r1, p2, a2, r2)
        local t = f:CreateTexture(nil, "BORDER")
        ok = crop(t, atlas, 0, 1, 0, 1) and ok
        t:SetPoint(p1, a1, r1)
        t:SetPoint(p2, a2, r2)
        return t
    end
    edge("!UI-Frame-Metal-EdgeLeft", "TOPLEFT", tl, "BOTTOMLEFT", "BOTTOMRIGHT", bl, "TOPRIGHT")
    edge("!UI-Frame-Metal-EdgeRight", "TOPLEFT", tr, "BOTTOMLEFT", "BOTTOMRIGHT", br, "TOPRIGHT")
    edge("_UI-Frame-Metal-EdgeBottom", "TOPLEFT", bl, "TOPRIGHT", "BOTTOMRIGHT", br, "BOTTOMLEFT")
    -- bandeau du haut : répété, pas étiré (son bois a du grain)
    local band = {}
    local function tile()
        local w, used, i = max(0, (f:GetWidth() or 0) + 17 - 2 * S), 0, 0
        while used < w and i < 12 do
            i = i + 1
            local t = band[i] or f:CreateTexture(nil, "BORDER")
            band[i] = t
            local part = min(128, w - used)
            ok = crop(t, "_UI-Frame-Metal-EdgeTop", 0, part / 128, 0, 1) and ok
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", tl, "TOPRIGHT", used, 0)
            t:SetSize(part, S)
            t:Show()
            used = used + part
        end
        for k = i + 1, #band do band[k]:Hide() end
    end
    f:SetScript("OnSizeChanged", tile)
    tile()
    if not ok then Kit.Border(f, { 0.35, 0.22, 0.10 }, 3) end
    return f
end

-- bouton de fermeture rouge du jeu
function Kit.Close(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 24, size or 24)
    local function tex(atlas, layer)
        local t = b:CreateTexture(nil, layer)
        t:SetAllPoints()
        return crop(t, atlas, 0, 1, 0, 1) and t or nil
    end
    local up = tex("128-RedButton-Exit", "ARTWORK")
    if up then
        local down, hl = tex("128-RedButton-Exit-Pressed", "ARTWORK"), tex("128-RedButton-Exit", "OVERLAY")
        hl:SetBlendMode("ADD")
        if down then
            down:Hide()
            b:SetScript("OnMouseDown", function() up:Hide(); down:Show() end)
            b:SetScript("OnMouseUp", function() down:Hide(); up:Show() end)
        end
        Kit.Glow(b, hl, 0.35)
    else
        local fs = Kit.Text(b, 14, 1, 0.82, 0)
        fs:SetPoint("CENTER")
        fs:SetText("x")
    end
    return b
end

-- petite fenêtre (marchand, mise en vente) : pierre + cadre du jeu
function Kit.Window(f, lift)
    local rock = Kit.Rock(f, 0.62)
    rock:ClearAllPoints()
    rock:SetPoint("TOPLEFT", 2, 0)
    rock:SetPoint("BOTTOMRIGHT", -2, 5)           -- ne dépasse pas sous le bord du cadre
    f.chrome = Kit.WindowFrame(f, false, lift)
    return f
end

-- filet horizontal (titres d'options, pied)
function Kit.Rule(parent, c)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetHeight(1)
    c = c or { 0.45, 0.33, 0.18 }
    t:SetTexture(Kit.WHITE)
    if t.SetGradient and CreateColor then
        t:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0.95), CreateColor(c[1], c[2], c[3], 0))
    else
        t:SetVertexColor(c[1], c[2], c[3], 0.6)
    end
    return t
end

---------------------------------------------------------------------------
-- Boutons, onglets, cases, champs
---------------------------------------------------------------------------
local DARK = { atlas = "common-dropdown-c-button", x = { 0.17, 0.83 }, y = { 0.17, 0.83 }, m = 0.17, d = 6 }
local function redParts(w, state)
    return {
        { "128-RedButton-Left" .. state, 0, 0.96, w },
        { "_128-RedButton-Center" .. state, 0, 1 },
        { "128-RedButton-Right" .. state, 1 - 110 / 292, 1, w },
    }
end

-- bouton du jeu ; style "red" (action) ou sombre ; b:SetLabel(texte) ; largeur absente : ajustée au texte
function Kit.Button(parent, text, width, height, style)
    local b = CreateFrame("Button", nil, parent)
    height = height or 18
    b:SetSize(width or 40, height)
    local up, down, hl, off
    if style == "red" then
        local w = (height + 2) * 110 / 128
        up = Kit.Three(b, redParts(w, ""), "BACKGROUND", 0, 1)
        down = up and Kit.Three(b, redParts(w, "-Pressed"), "BACKGROUND", 0, 1)
        off = up and Kit.Three(b, redParts(w, "-Disabled"), "BACKGROUND", 0, 1)
        hl = up and Kit.Three(b, redParts(w, ""), "BORDER", 0, 1)
    elseif style ~= "bare" then
        up = Kit.Nine(b, DARK, "BACKGROUND")
        hl = up and Kit.Nine(b, DARK, "BORDER")
    end
    if not up and style ~= "bare" then
        local back = b:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        fill(back, style == "red" and { 0.30, 0.03, 0.02 } or { 0.10, 0.09, 0.08 })
        Kit.Border(b, { 0.35, 0.22, 0.10 }, 1)
    end
    if hl then
        hl:SetBlendMode("ADD")
        Kit.Glow(b, hl, style == "red" and 0.45 or 0.55)
    end
    if down then down:Hide() end
    if off then off:Hide() end
    b.back = up
    local fs = Kit.Text(b, 11)
    fs:SetPoint("LEFT", 5, 0)
    fs:SetPoint("RIGHT", -5, 0)
    fs:SetJustifyH("CENTER")
    b.label = fs
    b.ink = C.gold
    function b:SetLabel(t) fs:SetText(t or "") end
    function b:FitWidth(extra) b:SetWidth(ceil(Kit.TextWidth(fs)) + (extra or 18)) end
    b:SetLabel(text)
    if text and not width then b:FitWidth(style == "bare" and 10 or 18) end
    local function paint()
        local on = not b.IsEnabled or b:IsEnabled()
        local c = on and b.ink or C.off
        fs:SetTextColor(c[1], c[2], c[3])
        if up then
            if off then                              -- gris du jeu (« Créer une enchère » inactif)
                off:SetShown(not on)
                up:SetShown(on)
            else
                up:SetDesaturated(not on)
                local v = on and 1 or 0.62
                up:SetVertexColor(v, v, v, 1)
            end
        end
    end
    b.Paint = paint
    b:HookScript("OnEnable", paint)
    b:HookScript("OnMouseDown", function()
        if b.IsEnabled and not b:IsEnabled() then return end
        if down then down:Show(); up:Hide() end
        fs:SetPoint("LEFT", 6, -1)
        fs:SetPoint("RIGHT", -4, -1)
    end)
    local function release()
        if down then
            down:Hide()
            up:SetShown(not off or not b.IsEnabled or b:IsEnabled())
        end
        fs:SetPoint("LEFT", 5, 0)
        fs:SetPoint("RIGHT", -5, 0)
    end
    b:HookScript("OnMouseUp", release)
    b:HookScript("OnHide", release)
    b:HookScript("OnDisable", function()
        release()
        paint()
    end)
    paint()
    return b
end

-- bouton « texte seul » (périodes, tri, langue) : lueur au survol ; choisi = halo doré du jeu (Kit.SetActive)
function Kit.Link(parent, text, height)
    local b = Kit.Button(parent, text, nil, height or 18, "bare")
    b.ink = C.mut
    local hl = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    hl:SetAllPoints()
    if not crop(hl, "options_list_hover", 0, 1, 0, 1) then hl:SetColorTexture(1, 1, 1, 0.08) end
    Kit.Glow(b, hl)
    b.Paint()
    return b
end

-- bouton « choisi » : halo doré derrière, texte blanc
function Kit.SetActive(b, on)
    if not b.sel then
        b.sel = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        b.sel:SetAllPoints()
        if not crop(b.sel, "options_list_active", 0, 1, 0, 1) then b.sel:SetColorTexture(1, 0.82, 0, 0.22) end
        b.idle = b.ink
    end
    b.sel:SetShown(on and true or false)
    b.ink = on and C.ink or b.idle
    b.Paint()
end

-- onglet interne de l'HV (« Enchères / Offres ») : celui du bas des fenêtres, retourné ; t:SetSelected(oui)
-- choisi : 25 px visibles, doré ; sinon 20, sombre. L'image porte une ombre : 8 px en haut et à droite, 4 à gauche
local TAB_SHADOW = 8
Kit.TAB_ON, Kit.TAB_OFF = 25 + TAB_SHADOW, 20 + TAB_SHADOW
function Kit.Tab(parent, text)
    local b = CreateFrame("Button", nil, parent)
    local ON, OFF = Kit.TAB_ON, Kit.TAB_OFF
    local fs = Kit.Title(b, 10)
    fs:SetText(text)
    b.label = fs
    b:SetSize(max(78, ceil(Kit.TextWidth(fs)) + 48), ON)
    b:SetHitRectInsets(4, 8, TAB_SHADOW, 0)
    local function parts(a) return { { "uiframe-" .. a .. "-left", 0, 1, 35 }, { "_uiframe-" .. a .. "-center", 0, 1 }, { "uiframe-" .. a .. "-right", 0, 1, 37 } } end
    local base = Kit.Three(b, parts("tab"), "BACKGROUND", 0, 0, 1, 1 - OFF / 36, ON - OFF)
    local sel = base and Kit.Three(b, parts("activetab"), "BACKGROUND", 0, 0, 1, 1 - ON / 42)
    local hl = base and Kit.Three(b, parts("tab"), "BORDER", 0, 0, 1, 1 - OFF / 36, ON - OFF)
    if not base then
        base = b:CreateTexture(nil, "BACKGROUND")
        base:SetAllPoints()
        fill(base, C.well)
        sel = b:CreateTexture(nil, "BORDER")
        sel:SetPoint("BOTTOMLEFT")
        sel:SetPoint("BOTTOMRIGHT")
        sel:SetHeight(2)
        fill(sel, C.gold)
    end
    if hl then
        hl:SetBlendMode("ADD")
        Kit.Glow(b, hl, 0.8)
    end
    function b:SetSelected(on)
        on = on and true or false
        sel:SetShown(on)
        base:SetShown(not on)
        if hl then hl:SetShown(not on) end
        fs:SetPoint("CENTER", b, "BOTTOM", -2, ((on and ON or OFF) - TAB_SHADOW) / 2 - 1)
        local c = on and C.ink or C.gold
        fs:SetTextColor(c[1], c[2], c[3])
    end
    b:SetSelected(false)
    return b
end

-- case à cocher du jeu ; le libellé est cliquable
function Kit.Check(parent, label)
    local c = CreateFrame("CheckButton", nil, parent)
    c:SetSize(17, 17)
    local back = c:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    if not crop(back, "checkbox-minimal", 0, 1, 0, 1) then
        fill(back, C.well)
        Kit.Border(c, { 0.45, 0.33, 0.18 }, 1)
    end
    c:SetCheckedTexture(Kit.WHITE)
    local ck = c:GetCheckedTexture()
    if ck then
        ck:ClearAllPoints()
        if crop(ck, "checkmark-minimal", 0, 1, 0, 1) then
            ck:SetAllPoints()
        else
            ck:SetPoint("TOPLEFT", 4, -4)
            ck:SetPoint("BOTTOMRIGHT", -4, 4)
            ck:SetVertexColor(1, 0.82, 0, 1)
        end
    end
    local fs = Kit.Title(c, 10)
    fs:SetPoint("LEFT", c, "RIGHT", 6, 0)
    fs:SetText(label or "")
    c.label = fs
    local w = ceil(Kit.TextWidth(fs)) + 12
    local hl = c:CreateTexture(nil, "BORDER")
    hl:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", w + 20, 0)
    if not crop(hl, "options_list_hover", 0, 1, 0, 1) then hl:SetColorTexture(1, 1, 1, 0.07) end
    c:SetHitRectInsets(0, -w, -2, -2)
    Kit.Glow(c, hl)
    return c
end

-- champ de saisie du jeu ; search = loupe à gauche
function Kit.Edit(parent, width, height, size, search)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width or 60, height or 20)
    box:SetAutoFocus(false)
    box:EnableMouse(true)
    box:SetFont(Kit.FONT, size or 11, "")
    box:SetTextColor(C.ink[1], C.ink[2], C.ink[3])
    box:SetTextInsets(search and 24 or 7, 7, 0, 0)
    local ok
    if search then
        ok = Kit.Three(box, {
            { "common-search-border-left", 0, 1, 8 }, { "common-search-border-middle", 0, 1 }, { "common-search-border-right", 0, 1, 8 },
        }, "BACKGROUND")
    else                                              -- case des montants de l'onglet « Vendre »
        local a = "auctionhouse-ui-inputfield-"
        ok = Kit.Three(box, { { a .. "left", 0, 1, 6 }, { a .. "middle", 0, 1 }, { a .. "right", 0, 1, 6 } }, "BACKGROUND", 0, 1, 0, 0.88)
    end
    if not ok then
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        fill(bg, C.well)
        Kit.Border(box, { 0.35, 0.25, 0.14 }, 1)
    end
    if search then
        local m = box:CreateTexture(nil, "OVERLAY")
        m:SetSize(11, 11)
        m:SetPoint("LEFT", 8, 0)
        if crop(m, "common-search-magnifyingglass", 0, 1, 0, 1) then m:SetVertexColor(0.75, 0.70, 0.62) else m:Hide() end
    end
    return box
end

-- barre de défilement du jeu : rail et curseur gris, chevrons aux deux bouts (12 px au-dessus et au-dessous) ; sb:SetActive(oui)
function Kit.ScrollBar(parent)
    local sb = CreateFrame("Slider", nil, parent)
    sb:SetOrientation("VERTICAL")
    sb:EnableMouse(true)
    sb:SetWidth(8)
    local track = sb:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    if not crop(track, "!minimal-scrollbar-small-track-middle", 0, 1, 0, 1) then track:SetColorTexture(1, 1, 1, 0.08) end
    sb:SetThumbTexture(Kit.WHITE)
    local thumb = sb:GetThumbTexture()
    if thumb then
        thumb:SetSize(8, 34)
        if not crop(thumb, "minimal-scrollbar-small-thumb-middle", 0, 1, 0.1, 0.16) then
            thumb:SetVertexColor(0.4, 0.4, 0.4, 1)
        end
        if thumb.SetDesaturated then thumb:SetDesaturated(true) end
    end
    local arrows = {}
    for i = 1, 2 do
        local b = CreateFrame("Button", nil, sb)
        b:SetSize(17, 11)
        b:SetPoint(i == 1 and "BOTTOM" or "TOP", sb, i == 1 and "TOP" or "BOTTOM", 0, i == 1 and 3 or -3)
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetAllPoints()
        if crop(t, i == 1 and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom", 0, 1, 0, 1) then
            if t.SetDesaturated then t:SetDesaturated(true) end
        else
            t:Hide()
        end
        b:SetScript("OnClick", function() sb:SetValue((sb:GetValue() or 0) + (i == 1 and -3 or 3)) end)
        arrows[i] = t
    end
    function sb:SetActive(on)
        if thumb then thumb:SetAlpha(on and 1 or 0) end
        for i = 1, 2 do arrows[i]:SetAlpha(on and 1 or 0.6) end
        sb:EnableMouse(on and true or false)
    end
    return sb
end

-- surbrillance d'une ligne : celle des listes de l'hôtel des ventes. Renvoie la texture de sélection (cachée).
function Kit.RowLights(row)
    local function tex(atlas, sub, c)
        local t = row:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetAllPoints()
        t:SetBlendMode("ADD")
        if not crop(t, atlas, 0, 1, 0, 1) then t:SetColorTexture(c[1], c[2], c[3], 0.3) end
        return t
    end
    local sel = tex("auctionhouse-ui-row-select", 1, { 0.5, 0.38, 0 })
    sel:SetAlpha(0.6)
    sel:Hide()
    Kit.Glow(row, tex("auctionhouse-ui-row-highlight", 2, { 0.1, 0.2, 0.6 }), 0.8)
    return sel
end

-- bande alternée des listes de l'HV, derrière une ligne ; renvoie la fonction stripe(rang)
function Kit.Stripe(row)
    local t = row:CreateTexture(nil, "BACKGROUND", nil, 0)
    t:SetAllPoints()
    return function(n)
        if not crop(t, n % 2 == 1 and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2", 0, 1, 0, 1) then
            t:SetColorTexture(1, 1, 1, n % 2 == 1 and 0.03 or 0)
        end
    end
end

-- couleur de qualité du jeu ; bleu et violet à peine éclaircis : nos noms sont petits
function Kit.Quality(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
    if not c then return 1, 1, 1 end
    local k = (q == 3 or q == 4) and 0.18 or 0
    return c.r + (1 - c.r) * k, c.g + (1 - c.g) * k, c.b + (1 - c.b) * k
end

-- icône d'objet : image du jeu et bord du jeu à la couleur de la qualité ; f:SetItem(texture, qualité)
local EDGE = { [0] = "gray", "white", "green", "blue", "purple", "orange", "artifact", "account" }
function Kit.Icon(parent, size, kind, small)      -- small : fin bord gris des listes de l'HV, sans couleur
    local f = CreateFrame(kind or "Frame", nil, parent)
    f:SetSize(size, size)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetPoint("TOPLEFT", 1, -1)
    f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.tex:SetTexCoord(Kit.CROP, 1 - Kit.CROP, Kit.CROP, 1 - Kit.CROP)
    local edge = f:CreateTexture(nil, "OVERLAY")
    local o = size * 0.06
    edge:SetPoint("TOPLEFT", -o, o)
    edge:SetPoint("BOTTOMRIGHT", o, -o)
    local plain
    function f:SetItem(texture, quality)
        self.tex:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        local ok = crop(edge, small and "auctionhouse-itemicon-small-border" or "dressingroom-itemborder-small-" .. (EDGE[quality or 1] or "white"), 0, 1, 0, 1)
        edge:SetShown(ok)
        if not ok then
            plain = plain or Kit.Border(f, C.mut, 1)
            local r, g, b = Kit.Quality(quality)
            for i = 1, 4 do plain[i]:SetColorTexture(r, g, b, 1) end
        end
    end
    return f
end

---------------------------------------------------------------------------
-- Barre de progression : celle des incantations du jeu
---------------------------------------------------------------------------
-- b:SetValue(0-1) glisse jusqu'à la valeur, avec une étincelle au bout ; b:Burst() = éclat de fin
function Kit.Progress(parent, height)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(height or 12)
    local function parts(a, w) return { { a, 0, 0.04, w }, { a, 0.04, 0.96 }, { a, 0.96, 1, w } } end
    local rail = Kit.Three(b, parts("ui-castingbar-background", 8), "BACKGROUND")
    if rail then
        rail:SetVertexColor(0.35, 0.35, 0.35, 1)
    else
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        fill(bg, C.well)
    end
    local bar = b:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMLEFT", 1, 1)
    local hasBar = crop(bar, "ui-castingbar-filling-standard", 0, 1, 0, 1)
    if hasBar then bar:SetVertexColor(0.62, 0.52, 0.42) else fill(bar, { 0.40, 0.27, 0.04 }) end   -- assombrie : un texte blanc est posé dessus
    Kit.Three(b, parts("ui-castingbar-frame", 8), "ARTWORK", 0, 1)
    local spark = b:CreateTexture(nil, "ARTWORK", nil, 2)
    spark:SetSize(5, (height or 12) + 10)
    if not crop(spark, "ui-castingbar-pip", 0, 1, 0, 1) then spark:SetColorTexture(1, 0.95, 0.7, 0.9) end
    local flash = Kit.Three(b, parts("ui-castingbar-full-glow-standard", 8), "ARTWORK", 3, 2)
    if flash then
        flash:SetBlendMode("ADD")
        flash:SetAlpha(0)
    end
    local now = 0
    local function draw(v)
        now = v
        local w = max(0, (b:GetWidth() or 0) - 2) * v
        bar:SetShown(w >= 1)
        spark:SetShown(w >= 3 and v < 1)
        if w < 1 then return end
        bar:SetWidth(w)
        if hasBar then crop(bar, "ui-castingbar-filling-standard", 0, v, 0, 1) end
        spark:ClearAllPoints()
        spark:SetPoint("CENTER", b, "LEFT", 1 + w, 0)
    end
    function b:SetValue(v)
        v = min(1, max(0, v or 0))
        local from = now
        if v <= from then
            Kit.Tween(b, "value", 0.01, function() draw(v) end)
        else
            Kit.Tween(b, "value", 0.3, function(p) draw(from + (v - from) * p) end, "NONE")
        end
    end
    function b:Burst()
        if not flash then return end
        Kit.Tween(b, "burst", 0.8, function(p) flash:SetAlpha(Kit.AnimOn() and min(1, (1 - p) * 2) or 0) end)
    end
    b:SetScript("OnSizeChanged", function() draw(now) end)
    draw(0)
    return b
end

---------------------------------------------------------------------------
-- Étincelles et tas de poussière
---------------------------------------------------------------------------
local STAR = "Interface\\Cooldown\\star4"

-- n étincelles violettes qui montent lentement en scintillant dans la zone de parent ; s:Layout(largeur, hauteur)
local function Sparkles(parent, n)
    local s = { list = {}, w = 0, h = 0 }
    local function place(e)
        e.t:ClearAllPoints()
        e.t:SetPoint("CENTER", parent, "BOTTOMLEFT", 6 + random() * max(1, s.w - 12), 5 + random() * max(1, s.h - 8))
    end
    for i = 1, n do
        local t = parent:CreateTexture(nil, "OVERLAY", nil, 2)
        local size = 7 + (i * 7 % 5) * 2
        t:SetSize(size, size)
        t:SetTexture(STAR)
        t:SetBlendMode("ADD")
        t:SetVertexColor(0.86, 0.62, 1)
        local e = { t = t, rest = (i % 3 == 0) and 0.25 or 0.75 }
        if t.CreateAnimationGroup then
            local ag = t:CreateAnimationGroup()
            ag:SetLooping("REPEAT")
            local dur, delay = 2.6 + (i * 5 % 7) * 0.45, (i * 3 % 8) * 0.5
            local function add(kind, d, wait)
                local a = ag:CreateAnimation(kind)
                a:SetDuration(d)
                a:SetStartDelay(delay + wait)
                return a
            end
            local up = add("Alpha", dur * 0.35, 0)
            up:SetFromAlpha(0)
            up:SetToAlpha(1)
            local down = add("Alpha", dur * 0.65, dur * 0.35)
            down:SetFromAlpha(1)
            down:SetToAlpha(0)
            add("Translation", dur, 0):SetOffset((i % 2 == 0) and 5 or -4, 11 + i % 4 * 3)
            ag:SetScript("OnLoop", function() place(e) end)
            e.group = ag
        end
        s.list[i] = e
    end
    function s:Layout(w, h)
        if w == self.w and h == self.h then return end
        self.w, self.h = w, h
        for _, e in ipairs(self.list) do place(e) end
    end
    -- joue, ou laisse des étincelles fixes (option coupée, scan en cours) ; rien ne tourne quand c'est caché
    function s:Sync()
        local on = Kit.AnimOn() and not quiet and parent:IsVisible()
        for _, e in ipairs(self.list) do
            if e.group and on then
                e.t:SetAlpha(0)
                if not e.group:IsPlaying() then e.group:Play() end
            else
                if e.group then e.group:Stop() end
                e.t:SetAlpha(e.rest)
            end
        end
    end
    parent:HookScript("OnShow", function() s:Sync() end)
    parent:HookScript("OnHide", function() s:Sync() end)
    sparklers[#sparklers + 1] = s
    return s
end

-- h = Kit.Dust(parent) ; h.frame est à ancrer par l'appelant : son bord HAUT = la surface du tas.
-- Deux dunes en dégradé (celle de devant plus sombre), crête éclairée, grains du jeu teintés, étincelles.
local GRAIN = "gamepad-actionbar-fx-magicdust2"
local COL = 2
local function crest(x) return 2.4 * sin(x / 9) + 1.7 * sin(x / 4.1 + 1) + 1.6 * sin(x / 23 + 2) end     -- -5,7 à +5,7
local function dune(x) return 3.2 * sin(x / 31 + 4) + 1.5 * sin(x / 11) + 0.8 * sin(x / 5 + 2) end
function Kit.Dust(parent)
    local f = CreateFrame("Frame", nil, parent)
    local ch = Kit.CHOICE.de
    local lit = { 0.80, 0.50, 1 }
    local back2 = { 0.16, 0.055, 0.27 }
    local GLOW = 34                       -- hauteur de la lueur sous la crête
    local grain = f:CreateTexture(nil, "ARTWORK", nil, 2)
    grain:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -4)
    grain:SetPoint("BOTTOMRIGHT")
    if crop(grain, GRAIN, 0.17, 0.83, 0.36, 0.92) then
        if grain.SetDesaturated then grain:SetDesaturated(true) end
        grain:SetVertexColor(0.75, 0.45, 1, 0.42)
        grain:SetBlendMode("ADD")
    else
        grain:Hide()
    end
    local h = { frame = f, cols = {}, n = 0, sparks = Sparkles(f, 14) }
    function h:Layout(w, height)
        w, height = max(1, floor(w or 1)), max(1, floor(height or 1))
        f:SetSize(w, height)
        if w ~= self.w or height ~= self.height then
            self.w, self.height = w, height
            local deep = height > 12          -- tas trop bas : surface plate
            local n = ceil(w / COL)
            for i = 1, n do
                local t = self.cols[i]
                if not t then
                    t = { a = f:CreateTexture(nil, "BACKGROUND"), b = f:CreateTexture(nil, "BORDER"), c = f:CreateTexture(nil, "ARTWORK"),
                        g = f:CreateTexture(nil, "BACKGROUND", nil, 1), d = f:CreateTexture(nil, "ARTWORK") }
                    fill(t.d, lit, 0.32)
                    Kit.Gradient(t.a, ch.low, ch.mid)
                    Kit.Gradient(t.b, ch.low, back2, 0.9)
                    Kit.Fade(t.g, ch.top)
                    fill(t.c, lit, 0.9)
                    self.cols[i] = t
                end
                local x = (i - 1) * COL
                local cw = min(COL, w - x)
                local top = height + (deep and floor(crest(x) + 0.5) or 0)
                t.a:ClearAllPoints()
                t.a:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 0)
                t.a:SetSize(cw, max(1, top))
                t.g:ClearAllPoints()
                t.g:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, max(0, top - GLOW))
                t.g:SetSize(cw, max(1, min(GLOW, top)))
                t.c:ClearAllPoints()
                t.c:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, max(0, top - 1))
                t.c:SetSize(cw, 1)
                local front = floor(max(height - 30, height * 0.45) + dune(x) * min(2.2, height / 26) + 0.5)
                t.b:ClearAllPoints()
                t.b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 0)
                t.b:SetSize(cw, max(1, front))
                t.d:ClearAllPoints()
                t.d:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, max(0, front - 1))
                t.d:SetSize(cw, 1)
                t.d:SetShown(deep)
                t.a:Show()
                t.g:Show()
                t.b:SetShown(deep)
                t.c:Show()
            end
            for i = n + 1, #self.cols do
                self.cols[i].a:Hide()
                self.cols[i].g:Hide()
                self.cols[i].d:Hide()
                self.cols[i].b:Hide()
                self.cols[i].c:Hide()
            end
        end
        self.sparks:Layout(w, height + 10)
        f:Show()
        self.sparks:Sync()
    end
    function h:Hide() f:Hide() end
    return h
end

-- un scan occupe le jeu : étincelles en pause
MP:On("SCAN_START", function() Kit.SetQuiet(true) end)
MP:On("SCAN_DONE", function() Kit.SetQuiet(false) end)
MP:On("SCAN_FAILED", function() Kit.SetQuiet(false) end)
