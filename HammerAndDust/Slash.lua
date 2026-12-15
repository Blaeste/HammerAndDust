-- Hammer & Dust : commandes /hd et /hammerdust.
local ADDON, MP = ...
local L = MP.L

local function Help()
    MP:Print(L["Commandes :"])
    print("  /hd - " .. L["ouvrir/fermer la fenêtre"])
    print("  /hd scan - " .. L["scan complet (hôtel des ventes ouvert)"])
    print("  /hd sacs - " .. L["onglet Sacs (vendre, HV ou désenchanter)"])
    print("  /hd options - " .. L["options"])
    print("  /hd " .. L["<lien d'objet>"] .. " - " .. L["historique de l'objet"])
    print("  /hd test - " .. L["ajouter des données de test et les afficher"])
    print("  /hd compact - " .. L["compacter l'historique maintenant"])
    print("  /hd reset - " .. L["effacer les données de ce royaume"])
end

local function Run(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$") or ""
    if not MP.db then
        MP:Print(L["Pas encore prêt, réessayez dans un instant."])
        return
    end
    -- lien d'objet collé (Maj-clic) ou numéro d'objet
    if msg:find("item:", 1, true) or msg:match("^%d+$") then
        MP.UI:ShowItem(msg:find("item:", 1, true) and msg or tonumber(msg))
        return
    end
    local cmd = (msg:match("^(%S*)") or ""):lower()

    if cmd == "" then
        MP.UI:Toggle()
    elseif cmd == "scan" then
        if not (MP.Scan and MP.Scan.CanStart) then
            MP:Print(L["Module de scan absent."])
            return
        end
        local ok, reason, secs = MP.Scan:CanStart()
        if ok then
            MP.Scan:Start()
        else
            MP:Print(MP.UI.ReasonText(reason, secs))
        end
    elseif cmd == "de" or cmd == "sacs" or cmd == "bags" then
        MP.UI:Show("de")
    elseif cmd == "options" or cmd == "option" or cmd == "opt" or cmd == "config" then
        MP.UI:Show("options")
    elseif cmd == "test" then
        if not (MP.DB and MP.DB.InjectTestData) then
            MP:Print(L["Module de données absent."])
            return
        end
        MP.DB:InjectTestData()        -- DB affiche déjà son message
        MP.UI:ShowItem(14047)
    elseif cmd == "compact" then
        if MP.DB and MP.DB.Compact then
            MP.DB:Compact()
            MP:Print(L["Compactage de l'historique lancé."])
        else
            MP:Print(L["Module de données absent."])
        end
    elseif cmd == "reset" then
        MP.UI:ConfirmReset()
    elseif cmd == "debug" then
        -- état des volets de la fenêtre : affiché et copié dans HammerAndDustDB.debug (lisible après /reload)
        local UI, out = MP.UI, {}
        local function fr(name, f)
            if not f then out[#out + 1] = name .. " = nil"; return end
            local w, h = f:GetSize()
            out[#out + 1] = string.format("%s shown=%s visible=%s size=%dx%d level=%d strata=%s alpha=%.2f children=%d regions=%d",
                name, tostring(f:IsShown()), tostring(f:IsVisible()), math.floor(w or 0), math.floor(h or 0),
                f:GetFrameLevel() or -1, tostring(f:GetFrameStrata()), f:GetEffectiveAlpha() or -1,
                select("#", f:GetChildren()), select("#", f:GetRegions()))
        end
        out[#out + 1] = "tab=" .. tostring(UI.tab) .. " docked=" .. tostring(UI.docked) .. " ahOpen=" .. tostring(MP.ahOpen)
        fr("frame", UI.frame)
        fr("content", UI.content)
        if UI.panes then
            for _, k in ipairs({ "price", "de", "options" }) do
                local p = UI.panes[k]
                fr("pane." .. k, p)
                if p and p.GetParent then fr("  parent." .. k, p:GetParent()) end
            end
        end
        fr("deList", UI.deList and UI.deList.frame)
        for i = 1, #out do print(out[i]) end
        MP.db.debug = out
    elseif cmd == "help" or cmd == "aide" or cmd == "?" then
        Help()
    else
        MP:Print(L["Commande inconnue : %s"], cmd)
        Help()
    end
end

SLASH_HAMMERDUST1 = "/hd"
SLASH_HAMMERDUST2 = "/hammerdust"
SlashCmdList.HAMMERDUST = Run
