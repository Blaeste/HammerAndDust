-- Hammer & Dust : traductions anglaises du moteur (DB.lua, Stats.lua, Scan.lua).
-- Clé = texte français affiché par MP.L["..."].
local ADDON, MP = ...
local L = MP.L_EN

-- DB.lua
L["Mode test : données factices jusqu'au /reload."] = "Test mode: fake data until /reload."
-- noms de repli des objets de test (si le client n'a pas encore le nom)
L["Poussière étrange"] = "Strange Dust"
L["Poussière d'âme"] = "Soul Dust"
L["Poussière de vision"] = "Vision Dust"
L["Poussière de rêve"] = "Dream Dust"
L["Poussière d'illusion"] = "Illusion Dust"
L["Essence éternelle supérieure"] = "Greater Eternal Essence"
L["Grand éclat brillant"] = "Large Brilliant Shard"
L["Cristal de nexus"] = "Nexus Crystal"
L["Étoffe de lin"] = "Linen Cloth"
L["Étoffe runique"] = "Runecloth"

-- Scan.lua (MP.Scan:ReasonText)
L["Ouvrez l'hôtel des ventes."] = "Open the auction house."
L["Scan déjà en cours."] = "A scan is already running."
L["Mode test actif : scan désactivé jusqu'au /reload."] = "Test mode active: scanning disabled until /reload."
L["Scan complet indisponible sur ce client."] = "Full scan is not available on this client."
L["Pas de réponse du serveur."] = "No answer from the server."
L["La liste a été vidée pendant la lecture (un autre addon a relancé un scan)."] = "The list was cleared while reading (another addon started a scan)."
L["Un autre addon vient de lancer un scan complet."] = "Another addon has just started a full scan."
L["Hôtel des ventes fermé pendant le scan."] = "Auction house closed during the scan."
L["Scan annulé."] = "Scan cancelled."
L["Erreur pendant le scan."] = "Error during the scan."
L["Prochain scan possible dans %d min."] = "Next scan possible in %d min."
L["Prochain scan possible dans %d s."] = "Next scan possible in %d s."
L["Données de prix vieilles de %d j : clique sur « Scan complet »."] = "Price data is %d d old: click \"Full scan\"."
L["Aucun scan encore : clique sur « Scan complet »."] = "No scan yet: click \"Full scan\"."

-- Stats.lua (fraîcheur : MP.Stats:FreshText)
L["À jour"] = "Up to date"
L["Auctionator"] = "Auctionator"
L["Vieux de %d j"] = "%d d old"
L["Périmé : %d j"] = "Outdated: %d d"
L["scanne l'HV"] = "scan the AH"
L["Aucune donnée"] = "No data"

-- Graph.lua
L["Pas de données"] = "No data"
L["HV, après taxe"] = "AH, after cut"
L["Désenchanté"] = "Disenchanted"
L["Marchand"] = "Vendor"
