-- Sale rates (#52): how fast an item sells, read through the sale-rate
-- port, and the slow-seller rule that Valuation applies. Internal to the
-- session core; Valuation and the tracker call it.
--
-- The sale-rate port has one function, lookup(itemLink), which gives the
-- item's sale rate, the share of its auctions that sell, as a fraction
-- from 0 to 1, and its sales per day, how many units sell a day across
-- the region; each nil when unknown. The in-game layer reads them from
-- TradeSkillMaster's region data (Integrations/TsmPrices.lua).

local _, ns = ...

local SaleRate = {}

-- The slow-seller threshold until the player sets one: an item that sells
-- less than 5% of the time is a slow seller.
SaleRate.DEFAULT_THRESHOLD = 5

-- A finite number from `low` up, and at most `high` when given, else nil.
local function numberIn(value, low, high)
  if type(value) ~= "number" or value ~= value or value < low or value == math.huge then
    return nil
  end
  if high and value > high then
    return nil
  end
  return value
end

-- The item's sales as the port gives them: { saleRate, soldPerDay }, each
-- nil when unknown, or nil when both are. A missing port, one that raises
-- an error, and answers that are no sale rate (not a number from 0 to 1)
-- or no sales per day (not a number from 0 up) are unknown, so they never
-- cost the player more than the figure.
function SaleRate.lookup(port, link)
  if type(port) ~= "table" or type(port.lookup) ~= "function" then
    return nil
  end
  local ok, saleRate, soldPerDay = pcall(port.lookup, link)
  if not ok then
    return nil
  end
  saleRate, soldPerDay = numberIn(saleRate, 0, 1), numberIn(soldPerDay, 0)
  if saleRate == nil and soldPerDay == nil then
    return nil
  end
  return { saleRate = saleRate, soldPerDay = soldPerDay }
end

-- Whether an item with these sales (as SaleRate.lookup gives them) is a
-- slow seller: its sale rate is known and below `threshold`, a whole
-- percent. An unknown sale rate never is. The rate is compared in tenths
-- of a percent, so that 0.05 is not below 5%.
function SaleRate.isSlow(sales, threshold)
  if not sales or not sales.saleRate or not threshold then
    return false
  end
  return math.floor(sales.saleRate * 1000 + 0.5) < threshold * 10
end

-- Whether `percent` can be a slow-seller threshold: a whole percent from
-- 1 to 99.
function SaleRate.isThreshold(percent)
  return type(percent) == "number" and percent == math.floor(percent) and percent >= 1 and percent <= 99
end

ns.SaleRate = SaleRate
