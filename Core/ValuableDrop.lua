-- Valuable drops (#54): the alert decision. A drop whose value (its
-- quantity times its item value) is at or above the player's threshold
-- is a valuable drop, and the in-game layer alerts the player to it.
-- Internal to the session core; the tracker calls it.

local _, ns = ...

local ValuableDrop = {}

-- The threshold until the player sets one: 10 gold.
ValuableDrop.DEFAULT_THRESHOLD = 100000

-- Whether `copper` can be a threshold: a whole number of copper from 1
-- up to the most money the client keeps.
function ValuableDrop.isThreshold(copper)
  return type(copper) == "number" and copper == math.floor(copper) and copper >= 1
    and copper <= ns.Money.MAX_COPPER
end

-- Whether a drop worth `value` copper is valuable at `threshold`: worth
-- at least the threshold.
function ValuableDrop.isValuable(value, threshold)
  return type(value) == "number" and value >= threshold
end

ns.ValuableDrop = ValuableDrop
