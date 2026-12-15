-- Hammer & Dust : traductions anglaises du désenchantement, du « meilleur choix » et des infobulles (Codeur 3).
-- Les textes de fraîcheur (À jour, Vieux de %d j, ...) sont dans enUS_Core.lua (Codeur 1).
local ADDON, MP = ...
local E = MP.L_EN

-- choix (infobulle, sacs, marchand)
E["Marchand"] = "Vendor"
E["HV"] = "AH"
E["HV net"] = "AH net"
E["Désench."] = "Disench."
E["Vendre au marchand"] = "Sell to vendor"
E["Vendre à l'HV"] = "Sell on the AH"
E["Désenchanter"] = "Disenchant"
E["Meilleur :"] = "Best:"
E["Meilleur (x%d) :"] = "Best (x%d):"
E["lié"] = "bound"
E["invendable"] = "cannot be sold"
E["pas de prix"] = "no price"
E["non désenchantable"] = "not disenchantable"
E["prix manquant"] = "missing price"
E["[%d DE]"] = "[%d DEs]"

-- avertissements de fraîcheur
E["des matériaux"] = "materials"
E["! Prix %s vieux de %d j : scanne l'HV"] = "! %s prices are %d d old: scan the AH"
E["! Prix %s d'Auctionator, âge inconnu : scanne l'HV"] = "! %s prices from Auctionator, unknown age: scan the AH"

-- liste « Sacs » : trois piles
E["Tes sacs valent %s si tu suis ces trois piles."] = "Your bags are worth %s if you follow these three piles."
E["Objet"] = "Item"
E["Actualiser"] = "Refresh"
E["Lecture des sacs..."] = "Reading bags..."
E["Aucun objet vendable dans les sacs."] = "No sellable item in your bags."
E["API des sacs indisponible"] = "Bag API unavailable"
E["Valeur"] = "Value"
E["Gain"] = "Gain"
E["Nom"] = "Name"
E["Rien à désenchanter : tes objets valent plus vendus entiers."] = "Nothing to disenchant: your items are worth more sold whole."
E["Rien à mettre en vente : l'HV ne paie pas mieux."] = "Nothing to auction: the AH does not pay more."
E["Rien pour le marchand : tes objets valent plus ailleurs."] = "Nothing for the vendor: your items are worth more elsewhere."
E["Prix des matériaux manquants : scanne l'HV."] = "Missing material prices: scan the AH."
E["Certains objets n'ont pas de prix : scanne l'HV."] = "Some items have no price: scan the AH."
E["Tous tes objets sont exclus."] = "All your items are excluded."
E["Aucun objet exclu ici."] = "No excluded item here."
E["Objets exclus : jamais proposés à la vente."] = "Excluded items: never offered for sale."
E["DE sans prix"] = "DE: no price"
E["DE ?"] = "DE ?"
E["HV sans prix"] = "no AH price"
E["HV ?"] = "AH ?"
E["âge ?"] = "age ?"
E["Matériaux"] = "Materials"
E["Écart trop faible : le marchand, c'est immédiat."] = "Too small a difference: the vendor pays right away."

-- matériaux d'un objet
E["%s ou %s"] = "%s or %s"
E["%s à %s"] = "%s to %s"
E["%s, à %s %%"] = "%s, %s %%"
E["Chances : observé sur %d DE"] = "Chances: observed over %d DEs"
E["Chances : table du jeu"] = "Chances: game table"
E[" (%d DE notés)"] = " (%d DEs recorded)"
E["Chargement..."] = "Loading..."
E["Prix HV"] = "AH price"

-- infobulle : ligne de prix
E["%s en vente, %s annonces"] = "%s on sale, %s auctions"
E["%s en vente"] = "%s on sale"
E["! Pas de prix HV : scanne l'HV"] = "! No AH price: scan the AH"
E["! Undercut : min %d %% sous la médiane"] = "! Undercut: min %d %% below median"
E["! Peu de ventes (%d annonces) : prix peu fiable"] = "! Few listings (%d auctions): unreliable price"
E["7 j"] = "7 d"
E["Échangeable avec le groupe : %s"] = "Tradable with group: %s"
E["Résultats possibles :"] = "Possible results:"
