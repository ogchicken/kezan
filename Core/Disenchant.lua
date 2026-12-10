-- The disenchant value of uncommon and rare armor and weapons: the
-- materials disenchanting gives, by the classic disenchant table, each
-- worth its own item value. Internal to the session core; Valuation calls
-- it.
--
-- The table is the classic-era one, written from public game knowledge,
-- not from any addon: the chances and quantities from warcraft.wiki.gg's
-- "Disenchanting tables" (https://warcraft.wiki.gg/wiki/Disenchanting_tables),
-- its classic rows (item level 65 and below), and each material's item ID
-- from its Wowhead Classic page (https://www.wowhead.com/classic/item=<ID>),
-- both read on 10 December 2026. Forever's table may differ: that needs an
-- in-game check.

local _, ns = ...

local Disenchant = {}

-- Item qualities (Enum.ItemQuality) and item classes (Enum.ItemClass).
local UNCOMMON_QUALITY = 2
local RARE_QUALITY = 3
local WEAPON = 2
local ARMOR = 4

-- The materials, by item ID.
local STRANGE_DUST = 10940
local SOUL_DUST = 11083
local VISION_DUST = 11137
local DREAM_DUST = 11176
local ILLUSION_DUST = 16204
local LESSER_MAGIC_ESSENCE = 10938
local GREATER_MAGIC_ESSENCE = 10939
local LESSER_ASTRAL_ESSENCE = 10998
local GREATER_ASTRAL_ESSENCE = 11082
local LESSER_MYSTIC_ESSENCE = 11134
local GREATER_MYSTIC_ESSENCE = 11135
local LESSER_NETHER_ESSENCE = 11174
local GREATER_NETHER_ESSENCE = 11175
local LESSER_ETERNAL_ESSENCE = 16202
local GREATER_ETERNAL_ESSENCE = 16203
local SMALL_GLIMMERING_SHARD = 10978
local LARGE_GLIMMERING_SHARD = 11084
local SMALL_GLOWING_SHARD = 11138
local LARGE_GLOWING_SHARD = 11139
local SMALL_RADIANT_SHARD = 11177
local LARGE_RADIANT_SHARD = 11178
local SMALL_BRILLIANT_SHARD = 14343
local LARGE_BRILLIANT_SHARD = 14344
local NEXUS_CRYSTAL = 20725

-- Each table is a list of item level bands, { fewest item level, most
-- item level, outcome, ... }, where each outcome is { material, fewest,
-- most, chance in percent }: disenchanting gives one of the outcomes, of
-- between fewest and most of the material, each quantity as likely.

-- Uncommon armor.
local UNCOMMON_ARMOR = {
  { 5, 15, { STRANGE_DUST, 1, 2, 80 }, { LESSER_MAGIC_ESSENCE, 1, 2, 20 } },
  { 16, 20, { STRANGE_DUST, 2, 3, 75 }, { GREATER_MAGIC_ESSENCE, 1, 2, 20 }, { SMALL_GLIMMERING_SHARD, 1, 1, 5 } },
  { 21, 25, { STRANGE_DUST, 4, 6, 75 }, { LESSER_ASTRAL_ESSENCE, 1, 2, 15 }, { SMALL_GLIMMERING_SHARD, 1, 1, 10 } },
  { 26, 30, { SOUL_DUST, 1, 2, 75 }, { GREATER_ASTRAL_ESSENCE, 1, 2, 20 }, { LARGE_GLIMMERING_SHARD, 1, 1, 5 } },
  { 31, 35, { SOUL_DUST, 2, 5, 75 }, { LESSER_MYSTIC_ESSENCE, 1, 2, 20 }, { SMALL_GLOWING_SHARD, 1, 1, 5 } },
  { 36, 40, { VISION_DUST, 1, 2, 75 }, { GREATER_MYSTIC_ESSENCE, 1, 2, 20 }, { LARGE_GLOWING_SHARD, 1, 1, 5 } },
  { 41, 45, { VISION_DUST, 2, 5, 75 }, { LESSER_NETHER_ESSENCE, 1, 2, 20 }, { SMALL_RADIANT_SHARD, 1, 1, 5 } },
  { 46, 50, { DREAM_DUST, 1, 2, 75 }, { GREATER_NETHER_ESSENCE, 1, 2, 20 }, { LARGE_RADIANT_SHARD, 1, 1, 5 } },
  { 51, 55, { DREAM_DUST, 2, 5, 75 }, { LESSER_ETERNAL_ESSENCE, 1, 2, 20 }, { SMALL_BRILLIANT_SHARD, 1, 1, 5 } },
  { 56, 60, { ILLUSION_DUST, 1, 2, 75 }, { GREATER_ETERNAL_ESSENCE, 1, 2, 20 }, { LARGE_BRILLIANT_SHARD, 1, 1, 5 } },
  { 61, 65, { ILLUSION_DUST, 2, 5, 75 }, { GREATER_ETERNAL_ESSENCE, 2, 3, 20 }, { LARGE_BRILLIANT_SHARD, 1, 1, 5 } },
}

-- Uncommon weapons: the same materials, but essences are likelier than
-- dust.
local UNCOMMON_WEAPONS = {
  { 6, 15, { STRANGE_DUST, 1, 2, 20 }, { LESSER_MAGIC_ESSENCE, 1, 2, 80 } },
  { 16, 20, { STRANGE_DUST, 2, 3, 20 }, { GREATER_MAGIC_ESSENCE, 1, 2, 75 }, { SMALL_GLIMMERING_SHARD, 1, 1, 5 } },
  { 21, 25, { STRANGE_DUST, 4, 6, 15 }, { LESSER_ASTRAL_ESSENCE, 1, 2, 75 }, { SMALL_GLIMMERING_SHARD, 1, 1, 10 } },
  { 26, 30, { SOUL_DUST, 1, 2, 20 }, { GREATER_ASTRAL_ESSENCE, 1, 2, 75 }, { LARGE_GLIMMERING_SHARD, 1, 1, 5 } },
  { 31, 35, { SOUL_DUST, 2, 5, 20 }, { LESSER_MYSTIC_ESSENCE, 1, 2, 75 }, { SMALL_GLOWING_SHARD, 1, 1, 5 } },
  { 36, 40, { VISION_DUST, 1, 2, 20 }, { GREATER_MYSTIC_ESSENCE, 1, 2, 75 }, { LARGE_GLOWING_SHARD, 1, 1, 5 } },
  { 41, 45, { VISION_DUST, 2, 5, 20 }, { LESSER_NETHER_ESSENCE, 1, 2, 75 }, { SMALL_RADIANT_SHARD, 1, 1, 5 } },
  { 46, 50, { DREAM_DUST, 1, 2, 20 }, { GREATER_NETHER_ESSENCE, 1, 2, 75 }, { LARGE_RADIANT_SHARD, 1, 1, 5 } },
  { 51, 55, { DREAM_DUST, 2, 5, 22 }, { LESSER_ETERNAL_ESSENCE, 1, 2, 75 }, { SMALL_BRILLIANT_SHARD, 1, 1, 3 } },
  { 56, 60, { ILLUSION_DUST, 1, 2, 22 }, { GREATER_ETERNAL_ESSENCE, 1, 2, 75 }, { LARGE_BRILLIANT_SHARD, 1, 1, 3 } },
  { 61, 65, { ILLUSION_DUST, 2, 5, 22 }, { GREATER_ETERNAL_ESSENCE, 2, 3, 75 }, { LARGE_BRILLIANT_SHARD, 1, 1, 3 } },
}

-- Rare armor and weapons alike: one shard, or at the top a small chance of
-- a Nexus Crystal instead.
local RARE = {
  { 1, 25, { SMALL_GLIMMERING_SHARD, 1, 1, 100 } },
  { 26, 30, { LARGE_GLIMMERING_SHARD, 1, 1, 100 } },
  { 31, 35, { SMALL_GLOWING_SHARD, 1, 1, 100 } },
  { 36, 40, { LARGE_GLOWING_SHARD, 1, 1, 100 } },
  { 41, 45, { SMALL_RADIANT_SHARD, 1, 1, 100 } },
  { 46, 50, { LARGE_RADIANT_SHARD, 1, 1, 100 } },
  { 51, 55, { SMALL_BRILLIANT_SHARD, 1, 1, 100 } },
  { 56, 65, { LARGE_BRILLIANT_SHARD, 1, 1, 99.5 }, { NEXUS_CRYSTAL, 1, 1, 0.5 } },
}

-- The table for an item's quality and class, or nil when it has none.
local TABLES = {
  [UNCOMMON_QUALITY] = { [ARMOR] = UNCOMMON_ARMOR, [WEAPON] = UNCOMMON_WEAPONS },
  [RARE_QUALITY] = { [ARMOR] = RARE, [WEAPON] = RARE },
}

-- The band of the item's table that holds its item level, or nil when
-- the table has no band for it. facts: the item's facts (quality,
-- itemLevel, classID).
local function bandOf(facts)
  local byClass = TABLES[facts.quality]
  local bands = byClass and byClass[facts.classID]
  if not bands or type(facts.itemLevel) ~= "number" then
    return nil
  end
  for _, band in ipairs(bands) do
    if facts.itemLevel >= band[1] and facts.itemLevel <= band[2] then
      return band
    end
  end
  return nil
end

-- The item the core asks the item facts and price source ports about for
-- a material: an item string, "item:<itemID>". C_Item.GetItemInfo and
-- every price addon Kezan reads take one (see ItemLinks.itemID).
function Disenchant.materialLink(itemID)
  return "item:" .. itemID
end

-- The item's expected disenchant value in whole copper, rounded down: the
-- sum over its materials of chance times the average quantity times
-- materialValue(itemID), the material's own item value. Nil when the table
-- does not cover the item. A material with no value counts as 0.
function Disenchant.expectedValue(facts, materialValue)
  local band = bandOf(facts)
  if not band then
    return nil
  end
  local total = 0
  for index = 3, #band do
    local itemID, fewest, most, chance = unpack(band[index])
    total = total + chance * (fewest + most) * (materialValue(itemID) or 0)
  end
  -- chance is a percent and (fewest + most) twice the average quantity.
  return math.floor(total / 200)
end

ns.Disenchant = Disenchant
