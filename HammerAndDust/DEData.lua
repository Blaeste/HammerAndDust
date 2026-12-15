-- Hammer & Dust : tables de désenchantement vanilla (Codeur 3).
-- Données uniquement, écrites par nous d'après les tables connues du jeu d'origine (cap 60).
-- ilvl = niveau d'objet DE BASE (GetItemInfo champ 4) ; seules les armes (classID 2) et armures (4).
local ADDON, MP = ...

local D = {}
MP.DEData = D

-- Identifiants des matériaux
local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local LMAGIC, GMAGIC = 10938, 10939
local LASTRAL, GASTRAL = 10998, 11082
local LMYSTIC, GMYSTIC = 11134, 11135
local LNETHER, GNETHER = 11174, 11175
local LETERNAL, GETERNAL = 16202, 16203
local SGLIM, LGLIM = 10978, 11084
local SGLOW, LGLOW = 11138, 11139
local SRAD, LRAD = 11177, 11178
local SBRIL, LBRIL = 14343, 14344
local NEXUS = 20725

-- Vert (qualité 2) : une ligne par tranche d'ilvl.
-- { min, max, dust, dustMin, dustMax, ess, essMin, essMax, shard (0 = aucun),
--   armor = { dust%, ess%, shard% }, weapon = { dust%, ess%, shard% }, wess = essence des armes si différente }
-- Le fragment tombe toujours à l'unité.
D.uncommon = {
    { 5, 15,  STRANGE, 1, 2,  LMAGIC, 1, 2,    0,     armor = { 80, 20, 0 },  weapon = { 20, 80, 0 } },
    { 16, 20, STRANGE, 2, 3,  GMAGIC, 1, 2,    SGLIM, armor = { 75, 20, 5 },  weapon = { 20, 75, 5 } },
    -- Forever : les armes vertes 21-30 donnent de l'essence magique supérieure, pas de l'astrale
    { 21, 25, STRANGE, 4, 6,  LASTRAL, 1, 2,   SGLIM, armor = { 75, 15, 10 }, weapon = { 15, 75, 10 }, wess = GMAGIC },
    { 26, 30, SOUL, 1, 2,     GASTRAL, 1, 2,   LGLIM, armor = { 75, 20, 5 },  weapon = { 20, 75, 5 },  wess = GMAGIC },
    { 31, 35, SOUL, 2, 5,     LMYSTIC, 1, 2,   SGLOW, armor = { 75, 20, 5 },  weapon = { 20, 75, 5 } },
    { 36, 40, VISION, 1, 2,   GMYSTIC, 1, 2,   LGLOW, armor = { 75, 20, 5 },  weapon = { 20, 75, 5 } },
    { 41, 45, VISION, 2, 5,   LNETHER, 1, 2,   SRAD,  armor = { 75, 20, 5 },  weapon = { 20, 75, 5 } },
    { 46, 50, DREAM, 1, 2,    GNETHER, 1, 2,   LRAD,  armor = { 75, 20, 5 },  weapon = { 20, 75, 5 } },
    { 51, 55, DREAM, 2, 5,    LETERNAL, 1, 2,  SBRIL, armor = { 75, 20, 5 },  weapon = { 22, 75, 3 } },
    { 56, 60, ILLUSION, 1, 2, GETERNAL, 1, 2,  LBRIL, armor = { 75, 20, 5 },  weapon = { 22, 75, 3 } },
    { 61, 65, ILLUSION, 2, 5, GETERNAL, 2, 3,  LBRIL, armor = { 75, 20, 5 },  weapon = { 22, 75, 3 } },
}

-- Bleu (qualité 3) et épique (qualité 4) : { min, max, out = { { id, chance 0-1, minQ, maxQ }, ... } }
-- Hors des bornes, la première / dernière ligne s'applique (voir Disenchant.lua).
D.rare = {
    { 1, 25,  out = { { SGLIM, 1, 1, 1 } } },
    { 26, 30, out = { { LGLIM, 1, 1, 1 } } },
    { 31, 35, out = { { SGLOW, 1, 1, 1 } } },
    { 36, 40, out = { { LGLOW, 1, 1, 1 } } },
    { 41, 45, out = { { SRAD, 1, 1, 1 } } },
    { 46, 50, out = { { LRAD, 1, 1, 1 } } },
    { 51, 55, out = { { SBRIL, 1, 1, 1 } } },
    { 56, 80, out = { { LBRIL, 0.995, 1, 1 }, { NEXUS, 0.005, 1, 1 } } },
}

D.epic = {
    { 1, 45,  out = { { SRAD, 1, 2, 4 } } },
    { 46, 50, out = { { LRAD, 1, 2, 4 } } },
    { 51, 55, out = { { SBRIL, 1, 2, 4 } } },
    { 56, 60, out = { { NEXUS, 1, 1, 1 } } },
    { 61, 88, out = { { NEXUS, 1, 1, 2 } } },
}

-- Objets jamais désenchantables : baguettes d'enchanteur + objets propres à Forever
D.exclude = {
    [11287] = true, [11288] = true, [11289] = true, [11290] = true,
    [247789] = true, [249144] = true, [249232] = true, [249234] = true, [249237] = true, [249385] = true,
}

-- Essences : [inférieure] = supérieure (3 inférieures = 1 supérieure, dans les deux sens)
D.essencePairs = {
    [LMAGIC] = GMAGIC,
    [LASTRAL] = GASTRAL,
    [LMYSTIC] = GMYSTIC,
    [LNETHER] = GNETHER,
    [LETERNAL] = GETERNAL,
}
-- sens inverse : [supérieure] = inférieure
D.essenceLesser = {}
for lesser, greater in pairs(D.essencePairs) do D.essenceLesser[greater] = lesser end

-- Tous les matériaux connus (ordre : poussières, essences, fragments, cristal)
D.mats = {
    STRANGE, SOUL, VISION, DREAM, ILLUSION,
    LMAGIC, GMAGIC, LASTRAL, GASTRAL, LMYSTIC, GMYSTIC, LNETHER, GNETHER, LETERNAL, GETERNAL,
    SGLIM, LGLIM, SGLOW, LGLOW, SRAD, LRAD, SBRIL, LBRIL,
    NEXUS,
}
D.isMat = {}
for i = 1, #D.mats do D.isMat[D.mats[i]] = true end

-- Sort Désenchantement et aura Forever qui modifie les résultats (échantillons ignorés)
D.SPELL_DISENCHANT = 13262
D.AURA_SALVAGER = 1283701
