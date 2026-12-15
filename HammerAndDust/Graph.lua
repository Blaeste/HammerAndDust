-- Hammer & Dust : graphique qui décide (MP.Graph), v1.5.1.
-- Le meilleur choix remplit le cadre ; la courbe est le prix HV net de taxe ; à droite, un libellé par valeur.
local ADDON, MP = ...
local L = MP.L
local Kit = MP.UIKit          -- Theme.lua
local C = Kit.C

local Graph = {}
MP.Graph = Graph

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local LABEL_W = 86                     -- colonne des libellés, à droite du tracé
local LABEL_GAP = 8                    -- entre le tracé et les libellés
local LABEL_STEP, LABEL_H = 28, 23     -- écart minimal entre deux libellés, hauteur du dernier
local GLOW = 100                       -- hauteur de la lueur sous la ligne
local COL = 2                          -- largeur d'une colonne de l'aire sous la courbe
local EDGE = 2                         -- épaisseur du bord du cadre : le remplissage reste à l'intérieur
local PAD_L, PAD_R = 3, 7               -- marges du tracé : le trait et le point restent dans le cadre
local DASH = 4                         -- pointillé : 4 px pleins, 4 px vides
local CURVE = { 1, 0.788, 0.310 }      -- ffc94f
local SHADE = { 0.02, 0.01, 0 }

local KEYS = { "ah", "de", "vendor" }
local NAMES = { ah = "HV, après taxe", de = "Désenchanté", vendor = "Marchand" }

local G = {}
G.__index = G

-- nombre exploitable (ni négatif, ni NaN, ni infini), sinon nil
local function num(v)
    if type(v) == "number" and v >= 0 and v < math.huge then return v end
end

-- or et argent, comme la maquette ; le format court du noyau cache l'argent dès 100 po (bon au-delà de 10 000 po)
local function money(v)
    if v >= 1000000 and v < 100000000 then return MP.FormatMoney(v - v % 100) end
    return MP.FormatMoney(v, true)
end

function Graph:Create(parent)
    local g = setmetatable({}, G)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(300, 150)
    g.frame = f

    -- fond et remplissage : coupés au bord (étincelles du tas)
    local plot = CreateFrame("Frame", nil, f)
    plot:SetPoint("TOPLEFT")
    plot:SetPoint("BOTTOMLEFT")
    plot:SetWidth(200)
    plot:SetClipsChildren(true)
    g.plot = plot
    Kit.Panel(plot, true)

    -- remplissage : dans un cadre coupé au bord, dont la hauteur monte au changement d'objet
    local inner = CreateFrame("Frame", nil, plot)
    inner:SetPoint("TOPLEFT", EDGE, -EDGE)
    inner:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
    inner:SetClipsChildren(true)
    local rise = CreateFrame("Frame", nil, inner)
    rise:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT")
    rise:SetPoint("BOTTOMRIGHT", plot, "BOTTOMRIGHT")
    rise:SetHeight(1)
    rise:SetClipsChildren(true)
    g.rise = rise

    -- courbe, traits et point : au-dessus de la poussière, jamais coupés (les marges PAD_L et PAD_R les gardent dans le cadre)
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints(plot)
    top:SetFrameLevel(plot:GetFrameLevel() + 6)
    g.top = top
    g.edge = Kit.Panel(top, "edge")

    g.glows, g.grains = {}, {}
    g.cols, g.dashes, g.shades, g.lines, g.joints = {}, {}, {}, {}, {}
    g.used = {}

    local dot = top:CreateTexture(nil, "OVERLAY", nil, 2)
    dot:SetSize(7, 7)
    dot:SetTexture(Kit.WHITE)
    if top.CreateMaskTexture and dot.AddMaskTexture then
        local mask = top:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask",
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(dot)
        dot:AddMaskTexture(mask)
    end
    g.dot = dot

    g.labels = {}
    for _, k in ipairs(KEYS) do
        local c = Kit.CHOICE[k].color
        g.labels[k] = {
            name = Kit.Text(top, 10, c[1], c[2], c[3]),
            price = Kit.Text(top, 11, C.ink[1], C.ink[2], C.ink[3]),
        }
    end

    g.empty = Kit.Text(top, 11, C.mut[1], C.mut[2], C.mut[3])
    g.empty:SetPoint("CENTER", plot, "CENTER")
    g.empty:SetText(L["Pas de données"])

    -- survol : ligne verticale + infobulle ; OnUpdate seulement pendant le survol
    local cursor = top:CreateTexture(nil, "OVERLAY")
    cursor:SetColorTexture(1, 1, 1, 0.35)
    cursor:SetWidth(1)
    cursor:Hide()
    g.cursor = cursor
    local hover = CreateFrame("Frame", nil, top)
    hover:SetAllPoints()
    hover:EnableMouse(true)
    g.hover = hover
    hover:SetScript("OnEnter", function()
        hover:SetScript("OnUpdate", function() g:UpdateHover() end)
    end)
    local function leave()
        hover:SetScript("OnUpdate", nil)
        g:HideHover()
    end
    hover:SetScript("OnLeave", leave)
    hover:SetScript("OnHide", leave)

    f:SetScript("OnSizeChanged", function() if g.d then g:Draw() end end)
    g:Clear()
    return g
end

---------------------------------------------------------------------------
-- Objets recyclés
---------------------------------------------------------------------------
-- pool = "cols" | "glows" | "grains" | "dashes" | "joints" (textures), "shades" | "lines" (lignes)
function G:Take(pool)
    local n = (self.used[pool] or 0) + 1
    self.used[pool] = n
    local t = self[pool][n]
    if not t then
        if pool == "cols" then
            t = self.rise:CreateTexture(nil, "ARTWORK")
        elseif pool == "grains" then                     -- relief de pierre, à l'échelle 1
            t = self.rise:CreateTexture(nil, "ARTWORK", nil, 2)
            t:SetTexture(Kit.ROCK)
            t:SetBlendMode("ADD")
            t:SetVertexColor(1, 0.88, 0.68, 0.45)
        elseif pool == "glows" then
            t = self.rise:CreateTexture(nil, "ARTWORK", nil, 1)
        elseif pool == "dashes" then
            t = self.top:CreateTexture(nil, "BACKGROUND")
        elseif pool == "joints" then
            t = self.top:CreateTexture(nil, "ARTWORK")
            Kit.Fill(t, CURVE)
            t:SetSize(2, 2)
        elseif pool == "shades" then
            t = self.top:CreateLine(nil, "BORDER")
            t:SetColorTexture(SHADE[1], SHADE[2], SHADE[3], 0.6)
            t:SetThickness(4.5)
        else
            t = self.top:CreateLine(nil, "ARTWORK")
            t:SetColorTexture(CURVE[1], CURVE[2], CURVE[3], 1)
            t:SetThickness(2)
        end
        self[pool][n] = t
    end
    t:Show()
    return t
end

-- cache les objets des tours précédents qui n'ont pas servi
function G:Trim()
    for _, pool in ipairs({ "cols", "glows", "grains", "dashes", "shades", "lines", "joints" }) do
        local list = self[pool]
        for i = (self.used[pool] or 0) + 1, #list do list[i]:Hide() end
    end
end

-- toutes les hauteurs (y) se comptent depuis le BAS du tracé ; ch = choix (dégradé sombre en bas, vif près de la ligne)
function G:Rect(x, w, h, ch)
    if w <= 0 or h <= 0 then return end
    local t = self:Take("cols")
    local g = self:Take("glows")
    if t.ch ~= ch then
        t.ch = ch
        Kit.Gradient(t, ch.low, ch.mid)
        Kit.Fade(g, ch.top)
    end
    local gh = min(GLOW, h)
    g:ClearAllPoints()
    g:SetPoint("BOTTOMLEFT", self.rise, "BOTTOMLEFT", x, h - gh)
    g:SetSize(w, gh)
    local r = self:Take("grains")
    r:ClearAllPoints()
    r:SetPoint("BOTTOMLEFT", self.rise, "BOTTOMLEFT", x, 0)
    r:SetSize(w, h)
    r:SetTexCoord((200 + x) / 1024, min(1, (200 + x + w) / 1024), max(0, (700 - h) / 1024), 700 / 1024)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", self.rise, "BOTTOMLEFT", x, 0)
    t:SetSize(w, h)
end

-- trait horizontal de x1 à x2 ; plein (thick px) ou pointillé de 1 px
function G:Level(x1, x2, y, c, thick)
    local x = x1
    while x < x2 do
        local w = thick and (x2 - x1) or min(DASH, x2 - x)
        local t = self:Take("dashes")
        Kit.Fill(t, c)
        t:ClearAllPoints()
        t:SetPoint("LEFT", self.top, "BOTTOMLEFT", x, y)
        t:SetSize(w, thick or 1)
        x = x + (thick and w or 2 * DASH)
    end
end

function G:Segment(x1, y1, x2, y2)
    if abs(x2 - x1) < 0.01 and abs(y2 - y1) < 0.01 then return end
    for _, pool in ipairs({ "shades", "lines" }) do
        local l = self:Take(pool)
        l:SetStartPoint("BOTTOMLEFT", self.top, x1, y1)
        l:SetEndPoint("BOTTOMLEFT", self.top, x2, y2)
    end
end

---------------------------------------------------------------------------
-- Données
---------------------------------------------------------------------------
-- d : voir SPEC-1.5.0.md, partie A
function G:SetData(d)
    local src = type(d) == "table" and d or {}
    local values, net = {}, {}
    local lo, hi
    local function see(v)
        if not hi or v > hi then hi = v end
        if not lo or v < lo then lo = v end
    end
    local n = max(0, floor(num(src.n) or 0))
    for i = 1, n do
        local v = num(src.net and src.net[i])
        if v then
            net[#net + 1] = { i = i, v = v }
            see(v)
        end
    end
    local low = lo                      -- plus bas prix de la courbe
    for _, k in ipairs(KEYS) do
        values[k] = num(src.values and src.values[k])
        if values[k] then see(values[k]) end
    end
    if not hi then return self:Clear() end

    -- une valeur sous 20 % du haut n'étire pas l'échelle : elle est bornée au bas du cadre
    hi = max(1, hi * 1.06)
    lo = low or hi
    for _, k in ipairs(KEYS) do
        local v = values[k]
        if v and v > hi * 0.2 and v < lo then lo = v end
    end
    self.lo, self.hi = min(lo, hi) * 0.72, hi
    self.d = {
        values = values, net = net, n = n, approx = src.approx,
        best = src.best and values[src.best] and src.best or nil,
        labels = src.labels or {}, rows = src.rows or {},
    }
    self:Draw()
end

function G:Clear()
    self.d = nil
    self.used = {}
    self:Trim()
    if self.dust then self.dust:Hide() end
    self.dot:Hide()
    for _, k in ipairs(KEYS) do
        self.labels[k].name:Hide()
        self.labels[k].price:Hide()
    end
    self:HideHover()
    local w = self.frame:GetWidth() or 0
    self.plot:SetWidth(max(1, w > LABEL_W + 30 and w - LABEL_W or w))
    self.empty:Show()
end

function G:X(i)
    local n = self.d.n
    if n <= 1 then return PAD_L + self.pw end
    return PAD_L + (i - 1) * self.pw / (n - 1)
end

-- nouvel objet : le remplissage monte, puis la courbe et les libellés apparaissent
function G:Reveal()
    if not self.d then return end
    local H = self.frame:GetHeight() or 0
    if H < 1 then return end
    Kit.Tween(self.rise, "rise", 0.28, function(p) self.rise:SetHeight(max(1, (self.frame:GetHeight() or H) * p)) end)
    Kit.Tween(self.top, "line", 0.45, function(p)
        local a = max(0, (p - 0.45) / 0.55)
        for _, pool in ipairs({ "shades", "lines", "joints", "dashes" }) do
            for _, t in ipairs(self[pool]) do t:SetAlpha(a) end
        end
        self.dot:SetAlpha(a)
        for _, k in ipairs(KEYS) do
            self.labels[k].name:SetAlpha(a)
            self.labels[k].price:SetAlpha(a)
        end
    end, "NONE")
end

---------------------------------------------------------------------------
-- Dessin
---------------------------------------------------------------------------
function G:Draw()
    local d = self.d
    local fw, H = self.frame:GetWidth() or 0, self.frame:GetHeight() or 0
    if not d or fw < 1 or H < 1 then return end      -- cadre pas encore placé : OnSizeChanged redessine
    local wide = fw > LABEL_W + 30                   -- trop étroit : pas de libellés, tout au tracé
    local W = wide and fw - LABEL_W or fw
    local right = max(PAD_L + 1, W - PAD_R)          -- place du dernier jour : la courbe et son remplissage s'arrêtent là
    self.pw = right - PAD_L
    self.plot:SetWidth(W)
    self.used = {}
    self.empty:Hide()
    self:HideHover()
    if not (self.rise.kitTweens and self.rise.kitTweens.rise and self.rise.kitTweens.rise.fn) then self.rise:SetHeight(H) end

    local lo, hi = self.lo, self.hi
    local up, down = min(8, H / 3), min(5, H / 3)
    local function Y(v) return max(down, min(H - up, (v - lo) / (hi - lo) * (H - up))) end

    -- points de la courbe ; un seul jour connu : niveau sur toute la largeur
    local pts, values, best = {}, d.values, d.best
    for k, p in ipairs(d.net) do pts[k] = { x = self:X(p.i), y = Y(p.v) } end
    local last = pts[#pts]
    local dotX, dotY = last and last.x, last and last.y
    if #pts == 1 then pts = { { x = PAD_L, y = dotY }, { x = right, y = dotY } } end
    local tailX = pts[#pts] and pts[#pts].x           -- au-delà : pas de relevé, niveau actuel en pointillé
    local ahY = values.ah and Y(values.ah) or dotY

    -- remplissage du meilleur choix
    local fillC = best and Kit.CHOICE[best]
    if best == "de" then
        if not self.dust then
            self.dust = Kit.Dust(self.rise)
            self.dust.frame:SetPoint("BOTTOMLEFT", self.rise, "BOTTOMLEFT")
        end
        self.dust:Layout(W, Y(values.de))
    elseif self.dust then
        self.dust:Hide()
    end
    if best == "vendor" then
        self:Rect(0, W, Y(values.vendor), fillC)
    elseif best == "ah" then
        if #pts == 0 then
            self:Rect(0, W, ahY, fillC)
        else
            local k, x = 1, pts[1].x
            if x <= PAD_L then self:Rect(0, x, pts[1].y, fillC) end      -- relevé dès le 1er jour : plein jusqu'au bord gauche
            while x < tailX do
                local w = min(COL, tailX - x)
                local mid = x + w / 2
                while k < #pts - 1 and pts[k + 1].x < mid do k = k + 1 end
                local a, b = pts[k], pts[k + 1]
                self:Rect(x, w, a.y + (b.y - a.y) * (mid - a.x) / (b.x - a.x), fillC)
                x = x + COL
            end
            if tailX < right - 0.5 then self:Rect(tailX, right - tailX, ahY, fillC) end
        end
    end

    -- niveaux : plein pour le gagnant, pointillé pour les autres ; la surface du tas suffit au DE gagnant
    for _, k in ipairs(KEYS) do
        local v = values[k]
        if v and k ~= "ah" and not (k == "de" and best == "de") then
            self:Level(2, W - 2, Y(v), Kit.CHOICE[k].color, k == best and 2 or nil)
        end
    end
    if #pts > 0 then
        if tailX < right - 0.5 then self:Level(tailX, right, ahY, Kit.CHOICE.ah.color) end
    elseif ahY then
        self:Level(2, W - 2, ahY, best == "ah" and CURVE or Kit.CHOICE.ah.color, best == "ah" and 2.5 or nil)
    end

    for k = 2, #pts do
        self:Segment(pts[k - 1].x, pts[k - 1].y, pts[k].x, pts[k].y)
        if k < #pts then                              -- bouche l'encoche entre deux segments
            local j = self:Take("joints")
            j:ClearAllPoints()
            j:SetPoint("CENTER", self.top, "BOTTOMLEFT", pts[k].x, pts[k].y)
        end
    end
    self.dot:SetShown(dotX ~= nil)
    if dotX then
        self.dot:ClearAllPoints()
        self.dot:SetPoint("CENTER", self.top, "BOTTOMLEFT", dotX, dotY)
    end
    self:Trim()
    self:DrawLabels(W, H, Y, wide)
end

function G:DrawLabels(W, H, Y, wide)
    local d = self.d
    -- cadre trop bas : on garde d'abord le gagnant, puis l'ordre HV, DE, marchand
    local room = (wide and H >= LABEL_H) and floor((H - LABEL_H) / LABEL_STEP) + 1 or 0
    local list = {}
    local function add(k)
        if d.values[k] and #list < room then
            list[#list + 1] = { k = k, rank = #list, t = max(0, H - Y(d.values[k]) - 12) }
        end
    end
    if d.best then add(d.best) end
    for _, k in ipairs(KEYS) do
        self.labels[k].name:Hide()
        self.labels[k].price:Hide()
        if k ~= d.best then add(k) end
    end
    table.sort(list, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.rank < b.rank
    end)
    for i = 2, #list do list[i].t = max(list[i].t, list[i - 1].t + LABEL_STEP) end
    local bottom = H - LABEL_H
    for i = #list, 1, -1 do
        list[i].t = min(list[i].t, bottom)
        bottom = list[i].t - LABEL_STEP
    end
    for _, e in ipairs(list) do
        local k, lab = e.k, self.labels[e.k]
        local x, width = W + LABEL_GAP, LABEL_W - LABEL_GAP
        lab.name:SetText(L[NAMES[k]])
        Kit.FitText(lab.name, width, 10, 8)
        lab.name:ClearAllPoints()
        lab.name:SetPoint("TOPLEFT", self.top, "TOPLEFT", x, -e.t)
        lab.name:Show()
        lab.price:SetText((k == "de" and d.approx and "~" or "") .. money(d.values[k]))
        Kit.FitText(lab.price, width, k == d.best and 12 or 11, 8)
        lab.price:ClearAllPoints()
        lab.price:SetPoint("TOPLEFT", self.top, "TOPLEFT", x, -e.t - 11)
        lab.price:Show()
    end
end

---------------------------------------------------------------------------
-- Survol : jour le plus proche du curseur
---------------------------------------------------------------------------
function G:HideHover()
    self.hoverIndex = nil
    self.cursor:Hide()
    if GameTooltip:IsOwned(self.hover) then GameTooltip:Hide() end
end

function G:UpdateHover()
    local d = self.d
    local left = self.top:GetLeft()
    if not d or d.n < 1 or not left or not self.pw then return end
    local rel = GetCursorPosition() / self.top:GetEffectiveScale() - left
    local i = d.n > 1 and floor((rel - PAD_L) / self.pw * (d.n - 1) + 1.5) or 1
    i = max(1, min(d.n, i))
    if i == self.hoverIndex then return end
    self.hoverIndex = i

    local x = self:X(i)
    self.cursor:ClearAllPoints()
    self.cursor:SetPoint("TOP", self.top, "TOPLEFT", x, 0)
    self.cursor:SetPoint("BOTTOM", self.top, "BOTTOMLEFT", x, 0)
    self.cursor:Show()

    local tip, label, rows = GameTooltip, d.labels[i], d.rows[i] or {}
    if not label and #rows == 0 then                  -- rien à dire sur ce jour
        if tip:IsOwned(self.hover) then tip:Hide() end
        return
    end
    tip:SetOwner(self.hover, "ANCHOR_CURSOR")
    tip:SetText(label or " ", 1, 1, 1)
    for _, r in ipairs(rows) do
        local c = r[3] or C.ink
        tip:AddDoubleLine(r[1] or "", r[2] or "", c[1], c[2], c[3], 1, 1, 1)
    end
    tip:Show()
end
