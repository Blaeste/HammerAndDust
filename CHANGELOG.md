# Changelog

## 1.6.0 — 2026-12-23
- Tooltips: choose what Hammer & Dust shows. Options > In tooltips has one box each for the median, quantity on sale, 7-day trend, price age, stack total, the three values, the best choice and the warnings, plus two quick choices: Full, or Compact (price and best choice only). Nothing changes until you touch them.
  Infobulles : choisis ce que Hammer & Dust affiche. Options > Dans les infobulles a une case pour la médiane, la quantité en vente, la tendance sur 7 jours, la fraîcheur du prix, le total de la pile, les trois valeurs, le meilleur choix et les avertissements, et deux choix rapides : Complet, ou Compact (prix et meilleur choix seulement). Rien ne change tant que tu n'y touches pas.
- Tooltips: they can stay hidden until you hold Shift, Ctrl or Alt. The open tooltip updates when you press or release the key. With Shift, the material details show at the same time. The key does not apply inside the Hammer & Dust windows.
  Infobulles : elles peuvent rester masquées tant que tu ne maintiens pas Maj, Ctrl ou Alt. L'infobulle ouverte se met à jour quand tu appuies ou relâches la touche. Avec Maj, le détail des matériaux s'affiche en même temps. La touche ne joue pas dans les fenêtres de Hammer & Dust.
- Fixed: hovering an item that was still loading, then a spell, could add the item's price to the spell tooltip.
  Corrigé : survoler un objet encore en chargement, puis un sort, pouvait ajouter le prix de l'objet à l'infobulle du sort.

## 1.5.1 — 2026-12-14
- New look made of the auction house's own textures: tabs, column headers, panels, striped rows, buttons, fields, scroll bar and gold refresh button. The Hammer & Dust tab now looks like the game's Buy / Sell / Auctions tabs. The wooden band and the flat colours are gone.
  Nouvel habillage fait des textures de l'hôtel des ventes : onglets, en-têtes de colonnes, panneaux, lignes en bandes, boutons, champs, barre de défilement et bouton doré d'actualisation. L'onglet Hammer & Dust ressemble maintenant aux onglets Acheter / Vendre / Enchères du jeu. Le bandeau de bois et les aplats de couleur disparaissent.
- Prices list: gold, silver and copper are lined up in columns.
  Liste des prix : or, argent et cuivre sont alignés en colonnes.
- Smaller text, icons and rows, close to the game's own sizes: more items on screen and fewer cut names.
  Textes, icônes et lignes plus petits, proches des tailles du jeu : plus d'objets à l'écran et moins de noms coupés.
- Quiet animations: the graph rises when you change item, the disenchant dust sparkles, the scan bar moves smoothly. They stop when the window is hidden. Options > Animations turns them off.
  Animations discrètes : le graphique monte quand tu changes d'objet, la poussière de désenchantement scintille, la barre de scan avance en douceur. Elles s'arrêtent fenêtre cachée. Options > Animations les désactive.
- Auction house: the scan button and its progress now sit in the window's own footer, and are shown only once (the top bar hides while the Hammer & Dust tab is open).
  Hôtel des ventes : le bouton de scan et sa progression sont dans le pied de la fenêtre du jeu, et ne s'affichent qu'une fois (la barre du haut se cache quand l'onglet Hammer & Dust est ouvert).
- Auction house: the Hammer & Dust logo takes the place of the portrait while our tab is open.
  Hôtel des ventes : le logo Hammer & Dust prend la place du portrait quand notre onglet est ouvert.
- Fixed: the Hammer & Dust tab was missing at the bottom of the auction house without Auctionator; with it, its page no longer stays behind ours.
  Corrigé : l'onglet Hammer & Dust manquait en bas de l'hôtel des ventes sans Auctionator ; avec lui, sa page ne reste plus affichée derrière la nôtre.
- Fixed: the posting window showed 12 / 24 / 48 h, but Forever auctions last 2 / 8 / 24 h. It now shows the game's own durations.
  Corrigé : la fenêtre de vente affichait 12 / 24 / 48 h, alors que les ventes durent 2 / 8 / 24 h sur Forever. Elle affiche maintenant les durées du jeu.

## 1.5.0 — 2026-12-14
- New window: a wooden title band with the tabs and the logo, larger text, the game's own icons, coins and title font. Same design inside the auction house tab.
  Nouvelle fenêtre : bandeau de bois avec les onglets et le logo, textes plus grands, icônes, pièces et police de titre du jeu. Même présentation dans l'onglet de l'hôtel des ventes.
- Prices tab: the item card says what to do in one sentence ("Disenchant it. You earn 56s more than at the auction house.") and the graph compares auction house (after the cut), disenchant and vendor on the same price scale. The best choice fills the graph.
  Onglet Prix : la fiche dit quoi faire en une phrase (« Désenchante-le. Tu gagnes 56 pa de plus qu'à l'hôtel des ventes. ») et le graphique compare hôtel des ventes (après taxe), désenchantement et marchand sur la même échelle. Le meilleur choix remplit le graphique.
- Bags tab: your bags are sorted into three piles (disenchant, auction house, vendor), each with its total. Clicks are unchanged.
  Onglet Sacs : tes sacs sont rangés en trois piles (désenchanter, hôtel des ventes, marchand), chacune avec son total. Les clics ne changent pas.
- Moved, not removed: minimum, median, averages, moving averages and trend are shown when you hover the item name or the graph. Right-click the "Qty" header to see the number of auctions, right-click "Item" to sort by price age.
  Déplacé, pas supprimé : minimum, médiane, moyennes, moyennes mobiles et tendance s'affichent au survol du nom de l'objet ou du graphique. Clic droit sur l'en-tête « Qté » pour voir le nombre d'annonces, clic droit sur « Objet » pour trier par âge du prix.
- Posting window: the "Suggested" button no longer covers the copper coin.
  Fenêtre de vente : le bouton « Conseillé » ne couvre plus la pièce de cuivre.
- Restart the game completely after updating: `/reload` does not load the new logo image.
  Relance complètement le jeu après la mise à jour : `/reload` ne charge pas la nouvelle image du logo.

## 1.4.11 — 2026-12-14
- Fixed: a single auction priced above 214,748 gold made the whole full scan fail while saving. Prices of any size are now saved and shown correctly, and an item that cannot be saved is skipped instead of losing the scan.
  Corrigé : une seule annonce à plus de 214 748 po faisait échouer tout le scan complet à l'enregistrement. Les prix de toute taille sont maintenant enregistrés et affichés correctement, et un objet impossible à enregistrer est sauté au lieu de perdre le scan.
- Fixed: the gold box of the posting window accepts up to 8 digits; a suggested price of 1,000,000 gold or more was cut to 6 digits.
  Corrigé : la case « or » de la fenêtre de vente accepte jusqu'à 8 chiffres ; un prix conseillé de 1 000 000 po ou plus était coupé à 6 chiffres.

## 1.4.10 — 2026-12-14
- New logo: the grumpy hammer, on the minimap button (round version), the addon list, the addon compartment and the options page. Restart the game completely to see it: `/reload` does not load new images.
  Nouveau logo : le marteau grognon, sur le bouton de minicarte (version ronde), la liste des addons, le compartiment et la page d'options. Relance complètement le jeu pour le voir : `/reload` ne charge pas les nouvelles images.

## 1.4.9 — 2026-12-12
- Vendor / AH / disenchant comparison: always based on the lowest price of the last scan, even when it is old (it used to switch to an average of medians).
  Comparaison marchand / HV / désenchantement : toujours basée sur le plus bas du dernier scan, même ancien (avant, elle passait à une moyenne des médianes).
- An orange "!" now marks the unreliable AH prices in the Bags tab and the merchant window: few auctions, undercut or old scan. Hover the item for the reason.
  Un « ! » orange signale maintenant les prix HV peu fiables dans l'onglet Sacs et la fenêtre du marchand : peu d'annonces, undercut ou scan ancien. Survole l'objet pour voir la raison.

## 1.4.8 — 2026-12-12
- Faster full scan: prices are read as soon as the server answers, while the addon checks in the background that the list is complete (no more waiting first). The scan also uses a larger share of each frame for a few seconds, and less if the game is already slow. The server's own answer time does not change.
  Scan complet plus rapide : les prix sont lus dès que le serveur répond, pendant que l'addon vérifie en arrière-plan que la liste est complète (plus d'attente avant de lire). Le scan utilise aussi une plus grande part de chaque image pendant quelques secondes, et moins si le jeu rame déjà. Le temps de réponse du serveur ne change pas.
- Posting: the suggested price is now always 1 copper under the lowest price of the last scan. The addon no longer raises it by itself, it warns instead: far under the median (undercut), under the vendor / disenchant floor, few auctions, old scan. The warnings follow the price you type.
  Mise en vente : le prix proposé est maintenant toujours 1 cuivre sous le plus bas du dernier scan. L'addon ne le relève plus tout seul, il prévient : très en dessous de la médiane (undercut), sous le plancher marchand / désenchantement, peu d'annonces, scan ancien. Les avertissements suivent le prix saisi.
- The lowest price is now the one of the last scan (not of the whole day), and ignores the starting price of bid-only auctions when a buyout exists.
  Le plus bas est maintenant celui du dernier scan (et non de toute la journée), et ignore le prix de départ des enchères sans achat immédiat quand un achat immédiat existe.

## 1.4.7 — 2026-12-12
- Full scan, more reliable: the auction list is now checked every second and read only once it has stopped growing. A scan no longer fails when the game's event is missing, and a partly received list is no longer saved as a full scan. The server gets 120 s to answer instead of 60.
  Scan complet plus fiable : la liste des annonces est vérifiée chaque seconde et lue seulement quand elle ne grossit plus. Le scan n'échoue plus si l'événement du jeu manque, et une liste reçue en partie n'est plus enregistrée comme un scan complet. Le serveur a 120 s pour répondre au lieu de 60.
- 15-minute limit: counted from the request (even without an answer), for the whole account, and including full scans started by other addons. The button shows the countdown instead of letting a scan fail, and a failure message says when to try again.
  Limite de 15 minutes : comptée depuis la demande (même sans réponse), pour tout le compte, et en incluant les scans complets lancés par d'autres addons. Le bouton affiche le compte à rebours au lieu de laisser le scan échouer, et le message d'échec dit quand réessayer.
- The last 20 scan requests and results are kept in the saved variables (`scanLog`) to help with bug reports.
  Les 20 dernières demandes et réponses de scan sont gardées dans les données sauvegardées (`scanLog`), utile pour les rapports de bug.

## 1.4.6 — 2026-12-12
- Opening the auction house now goes straight to the Hammer & Dust tab, on Bags (option "Open the AH on Hammer & Dust > Bags", on by default; needs the AH tab option).
  À l'ouverture de l'HV, on arrive directement sur l'onglet Hammer & Dust, page Sacs (option « Ouvrir l'HV directement sur Hammer & Dust > Sacs », active par défaut ; demande l'option onglet dans l'HV).

## 1.4.5 — 2026-12-12
- Bags tab: the "All sellable items" checkbox is removed; the list always shows every sellable item (except the excluded ones).
  Onglet Sacs : la case « Tous les objets vendables » est retirée ; la liste montre toujours tous les objets vendables (sauf les exclus).

## 1.4.4 — 2026-12-12
- Bags tab: back to the "Excluded (N)" / "Back" button at the bottom (the 1.4.3 checkbox is removed).
  Onglet Sacs : retour au bouton « Exclus (N) » / « Retour » en bas (la case de la 1.4.3 est retirée).

## 1.4.3 — 2026-12-12
- Bags tab: the excluded items are shown with a "See excluded (N)" checkbox at the top (instead of a button at the bottom). Checked: only the excluded items, middle-click one to bring it back.
  Onglet Sacs : les objets exclus s'affichent avec une case « Voir les exclus (N) » en haut (au lieu d'un bouton en bas). Cochée : seulement les exclus, clic du milieu pour en remettre un.

## 1.4.2 — 2026-12-12
- Bags tab: an excluded item now leaves the list (and the total) and can no longer be posted. The "Excluded (N)" button at the bottom shows the excluded items: middle-click one to bring it back, "Back" to return.
  Onglet Sacs : un objet exclu sort maintenant de la liste (et du total) et ne peut plus être mis en vente. Le bouton « Exclus (N) » en bas affiche les objets exclus : clic du milieu pour en remettre un, « Retour » pour revenir.

## 1.4.1 — 2026-12-12
- Bags tab: middle-click an item to exclude it (greyed, marked "excluded", left out of the total); middle-click again to bring it back. Same exclusion list as the merchant window, both ways. The row tooltip lists the four clicks: left = post, right = item card, middle = exclude, Shift = link.
  Onglet Sacs : clic du milieu sur un objet pour l'exclure (grisé, marqué « exclu », retiré du total) ; nouveau clic du milieu pour le remettre. Même liste d'exclusion que la fenêtre du marchand, dans les deux sens. L'infobulle de la ligne rappelle les quatre clics.
- Merchant window: middle-click excludes too, like right-click. The disenchant icon now reacts to the left button only.
  Fenêtre du marchand : le clic du milieu exclut aussi, comme le clic droit. L'icône de désenchantement ne réagit plus qu'au clic gauche.

## 1.4.0 — 2026-12-12
- New: post from the Bags tab. With the auction house open, left-click an item: a window suggests a price (1 copper under the lowest of the last scan, the median if that lowest is abnormal, never under the vendor / disenchant floor), lets you change price, quantity and duration, and shows the deposit, the AH cut and the net. Nothing is posted until you click "Post". Right-click opens the item card with its graph. Shift-click still links the item in chat.
  Nouveau : mise en vente depuis l'onglet Sacs. HV ouvert, clic gauche sur un objet : une fenêtre propose un prix (1 cuivre sous le plus bas du dernier scan, la médiane si ce plus bas est anormal, jamais sous le plancher marchand / désenchantement), permet de corriger prix, quantité et durée, et affiche le dépôt, la commission et le net. Rien n'est posté sans clic sur « Mettre en vente ». Clic droit : fiche de l'objet avec son graphique. Maj-clic : lien dans le chat.
- The reagent bag is now read too (Bags tab and merchant window).
  Le sac de réactifs est maintenant lu aussi (onglet Sacs et fenêtre du marchand).

## 1.3.0 — 2026-12-12
- Renamed: MarketPulse is now **Hammer & Dust** (another addon already uses the MarketPulse name). Folder `HammerAndDust`, saved data `HammerAndDustDB`, commands `/hd` and `/hammerdust` (`/mp` is gone).
  Nouveau nom : MarketPulse s'appelle désormais **Hammer & Dust** (un autre addon porte déjà le nom MarketPulse). Dossier `HammerAndDust`, données `HammerAndDustDB`, commandes `/hd` et `/hammerdust` (`/mp` est retiré).

## 1.2.4 — 2026-12-12
- Safer one-click disenchant: no macro any more. The button casts Disenchant and targets the item through the game's secure button (target-bag / target-slot), which only uses the item if the spell is waiting for an item target: if the cast fails (global cooldown, another action), the item is never used or equipped. Right before the click, Hammer & Dust also checks that the bag slot still holds exactly that item; if not, nothing happens and the list refreshes.
  Désenchantement en un clic plus sûr : plus de macro. Le bouton lance Désenchantement et vise l'objet via le bouton sécurisé du jeu (target-bag / target-slot), qui n'utilise l'objet que si le sort attend une cible d'objet : si le sort échoue (temps de recharge global, autre action), l'objet n'est jamais utilisé ni équipé. Juste avant le clic, Hammer & Dust vérifie aussi que l'emplacement contient toujours exactement cet objet ; sinon rien ne se passe et la liste se met à jour.

## 1.2.3 — 2026-12-12
- Fix: the "To disenchant" list of the merchant window stayed empty (a secure frame cannot be anchored to a text).
  Correctif : la liste « À désenchanter » du marchand restait vide (un cadre sécurisé ne peut pas s'ancrer à un texte).
- Fix: rare tooltip error when an item disappears from the bags while its tooltip is shown.
  Correctif : erreur d'infobulle rare quand un objet quitte les sacs pendant l'affichage de son infobulle.

## 1.2.2 — 2026-12-12
- Disenchant detail: every possible result now shows its chance, the quantity, the value of that result (average quantity x material price) and the unit price. Shown with Shift in tooltips, and always when hovering the "To disenchant" list of the merchant window.
  Détail du désenchantement : chaque résultat possible affiche sa chance, la quantité, la valeur de ce résultat (quantité moyenne x prix du matériau) et le prix unitaire. Avec Maj dans les infobulles, et toujours au survol de la liste « À désenchanter » du marchand.

## 1.2.1 — 2026-12-12
- Merchant window: right-click an item (sell list or disenchant list, e.g. a fishing pole) to never offer it again. The "Excluded (N)" button now opens the list of excluded items: click one to restore it, "Back" to return.
  Fenêtre du marchand : clic droit sur un objet (liste de vente ou de désenchantement, ex. canne à pêche) pour ne plus jamais le proposer. Le bouton « Exclus (N) » ouvre la liste des exclus : clic sur un objet pour le remettre, « Retour » pour revenir.

## 1.2.0 — 2026-12-12
- New: advice window docked to the merchant. "Sell to the vendor" lists the bag items whose best choice is the vendor (grey items included): click sells one, right-click never offers it again ("Excluded" button to undo), "Sell all" sells them one by one.
  Nouveau : fenêtre de conseils collée au marchand. « À vendre au marchand » liste les objets des sacs dont le meilleur choix est le marchand (gris compris) : clic = vendre, clic droit = ne plus jamais le proposer (bouton « Exclus » pour annuler), « Tout vendre » les vend un par un.
- Enchanters only: "To disenchant" lists the items worth more disenchanted; one click on the icon disenchants the item (secure button, hidden in combat). For other characters, disenchanting is no longer counted as a choice in this window.
  Enchanteurs seulement : « À désenchanter » liste les objets qui valent plus désenchantés ; un clic sur l'icône désenchante l'objet (bouton sécurisé, caché en combat). Pour les autres personnages, le désenchantement n'est pas compté dans cette fenêtre.
- Option: "Advice window at merchants" (on by default).

## 1.1.10 — 2026-12-12
- Tooltip: the AH value in the choice block is labelled "AH net" (after the 5 % cut), to tell it apart from the gross min price above.
  Infobulle : la valeur HV du bloc de choix s'appelle « HV net » (après la commission de 5 %), pour la distinguer du prix min brut.
- Tooltip: "0 auctions" (data from scans before 1.1.2) is no longer shown.
  Infobulle : « 0 annonce » (données de scans d'avant 1.1.2) n'est plus affiché.

## 1.1.9 — 2026-12-12
- The Vendor / AH / Disenchant block now always has a "Hammer & Dust" title, also on bound items without an AH price line.
  Le bloc Marchand / HV / Désench. a toujours un titre « Hammer & Dust », même sur les objets liés sans ligne de prix HV.

## 1.1.8 — 2026-12-12
- Fix: no "no AH price" warning on items without a vendor price (conjured mage food/water, quest items): they cannot be auctioned.
  Correctif : plus d'alerte « pas de prix HV » sur les objets sans prix marchand (eau/pain de mage, objets de quête).
- Fix: items not yet cached (Dungeon Journal, chat links) now get the Hammer & Dust lines as soon as the game loads them.
  Correctif : les objets pas encore en cache (Dungeon Journal, liens) reçoivent les lignes Hammer & Dust dès leur chargement.

## 1.1.7 — 2026-12-12
- New options (on by default): hide the game's "Sell Price" line (also when Bagnon redraws it), and shorten the blue group-trade text to "Tradable with group: <time>".
  Nouvelles options (actives par défaut) : masquer la ligne « Prix de vente » du jeu (même redessinée par Bagnon), et raccourcir le texte bleu d'échange en « Échangeable avec le groupe : <temps> ».

## 1.1.6 — 2026-12-11
- Fix: Options and Bags tabs were empty (their area measured 0x0); the content area is now anchored to the window itself.
  Correctif : onglets Options et Sacs vides (zone de 0x0) ; la zone de contenu est ancrée sur la fenêtre elle-même.
- Fix: Options > AddOns > Hammer & Dust entry (a local name hid the game's `Settings` API).
  Correctif : entrée Options > AddOns > Hammer & Dust (un nom local masquait l'API `Settings` du jeu).
- `/hd debug` prints the window layout (and saves it in the SavedVariables).

## 1.1.5 — 2026-12-11
- Own logo (price pulse + gold coin) on the minimap button, the addon list and the addon compartment.
  Logo maison (courbe de prix + pièce d'or) sur le bouton de minicarte, la liste des addons et le compartiment.
- Options: right-click the minimap button or the compartment entry, `/hd options`, or Game menu > Options > AddOns > Hammer & Dust.
  Options : clic droit sur le bouton de minicarte ou l'entrée du compartiment, `/hd options`, ou Menu > Options > AddOns > Hammer & Dust.

## 1.1.4 — 2026-12-11
- New warnings in tooltips and on the item sheet, each configurable in Options with a default:
  Nouveaux avertissements dans les infobulles et sur la fiche, chacun réglable dans Options avec une valeur par défaut :
  - no AH price for a sellable item (on) / aucun prix HV pour un objet vendable (activé) ;
  - few listings: under 3 auctions / peu de ventes : moins de 3 annonces ;
  - undercut: min more than 30 % below the median / undercut : min à plus de 30 % sous la médiane.
- Options tab reorganised (data block moved to the right column).
  Onglet Options réorganisé (bloc Données dans la colonne de droite).

## 1.1.3 — 2026-12-11
- Grey (junk) items are ignored in tooltips and the Bags tab (option, on by default).
  Les objets gris (camelote) sont ignorés dans les infobulles et l'onglet Sacs (option, activée par défaut).
- New option: only advise AH or disenchant if they earn at least N silver more than the vendor (default 10 silver, "Default" button); otherwise "Sell to vendor".
  Nouvelle option : conseiller l'HV ou le désenchantement seulement s'ils rapportent au moins N pa de plus que le marchand (10 pa par défaut, bouton « Défaut ») ; sinon « Vendre au marchand ».

## 1.1.2 — 2026-12-11
- Shorter tooltip: price then (median) on the first line, quantities rounded (3.8k) on their own line, then stack total, vendor / AH / disenchant, best.
  Infobulle plus étroite : prix puis (médiane), quantités arrondies (3.8k) sur leur propre ligne, puis total de la pile, marchand / HV / désenchant, meilleur.
- Forever does not send the seller in the full scan: the "sellers" column now counts auctions.
  Forever ne transmet pas le vendeur dans le scan complet : la colonne « vendeurs » compte maintenant les annonces.
- Realm name is empty on Forever: data is now stored under "Forever-<faction>" (existing data moved automatically).
  Le nom de royaume est vide sur Forever : données rangées sous « Forever-<faction> » (reprise automatique).

## 1.1.1 — 2026-12-11
- Prices use the game's gold / silver / copper coin icons instead of coloured letters.
  Les prix utilisent les icônes de pièces or / argent / cuivre du jeu au lieu de lettres colorées.

## 1.1.0 — 2026-12-11
- **Auction house tab**: Hammer & Dust now lives in its own tab of the auction house window, like Auctionator (the free window `/hd` stays for use away from the AH).
  **Onglet dans l'HV** : Hammer & Dust est un onglet de la fenêtre de l'hôtel des ventes, comme Auctionator (la fenêtre `/hd` reste pour l'usage hors HV).
- Auctionator-style item list: icons, quality colours, sortable columns (Min, Median, 7 d, Qty, Sellers, Age), freshness dot.
  Liste style Auctionator : icônes, couleurs de qualité, colonnes triables, pastille de fraîcheur.
- **Best choice** between vendor, auction house (net of the 5 % cut) and disenchant: three tiles on the item sheet, a "Best:" line in tooltips, and a "Bags" tab with advice for every sellable item and the total.
  **Meilleur choix** entre marchand, HV (net de 5 % de commission) et désenchanter : trois tuiles sur la fiche, ligne « Meilleur : » dans l'infobulle, onglet « Sacs » avec conseil et total.
- **Old data warning**: green / yellow / red freshness everywhere, "scan the AH" warning when prices are older than 3 days (setting), reminder and blinking Scan button when the last scan is older than 24 h.
  **Alerte données vieilles** : fraîcheur verte / jaune / rouge partout, avertissement au-delà de 3 jours (réglable), rappel et bouton Scan qui clignote si le dernier scan a plus de 24 h.
- Fixes from review: `/hd test` uses a separate fake realm until `/reload`; disenchant value stays estimated (`~`) when a rare material has no price; layout anchors.
  Correctifs : `/hd test` dans un royaume factice jusqu'au `/reload` ; valeur DE estimée (`~`) si un matériau rare n'a pas de prix ; ancrages.

## 1.0.0 — 2026-12-11
First version / Première version.
- Full auction house scan (`C_AuctionHouse.ReplicateItems`) read in time-budgeted slices, auto-scan option, bar above the auction house window.
  Scan complet de l'HV lu par tranches à budget fixe, option de scan automatique, barre au-dessus de la fenêtre de l'HV.
- Compact per-day price history (min, median, average, quantity, sellers), weekly compaction after 14 days, pruned after 90 days. Stored per realm and faction.
  Historique compact par jour (min, médiane, moyenne, quantité, vendeurs), regroupé par semaine après 14 jours, supprimé après 90 jours. Rangé par royaume et faction.
- Price window: search, line graph, volume bars, short/long moving averages, trend and 1/7/30-day change.
  Fenêtre des prix : recherche, courbes, barres de volume, moyennes mobiles courte/longue, tendance et variation 1/7/30 jours.
- Disenchant value (vanilla tables + learning from real disenchants), "disenchant or sell" verdict in tooltips, item panel and bag list.
  Valeur de désenchantement (tables vanilla + apprentissage), verdict « désenchanter ou vendre » dans les infobulles, la fiche objet et la liste des sacs.
- English and French, minimap button, addon compartment entry, `/hd` commands.
  Anglais et français, bouton de minicarte, entrée dans le compartiment d'addons, commandes `/hd`.
