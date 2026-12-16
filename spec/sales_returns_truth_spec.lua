-- Cancelled mail against what really happened: random postings of one
-- item, some units of each sold and the rest of its auctions cancelled,
-- every cancel named (Sales:auctionCancelled), and the sales' money and
-- the cancelled mail taken in a random order, a mail's attachments taken
-- all at once (AutoLootMailItem) or one at a time. Once every mail is
-- taken, each posting must read as sold and cancelled as it really was.
local support = require("spec.support.sales")
local trackerSupport = require("spec.support.tracker")

local MAIN = "Farmer-Realm"
local SILK_ID = 4306
local SILK = trackerSupport.itemLink(SILK_ID, "Silk Cloth")
local SEEDS = 80
-- A cancelled auction comes back in attachments of at most this many.
local STACK = 20

local function shuffle(list)
  for index = #list, 2, -1 do
    local other = math.random(1, index)
    list[index], list[other] = list[other], list[index]
  end
end

-- One auction of a posting: what sells of it, in sale mails, and what is
-- cancelled, as a cancelled mail. A commodity's auction can sell in part;
-- an item's auction sells whole or not at all.
local function settleAuction(auction, commodity, price, mails, cancels, real)
  local left = auction.units
  if commodity then
    for _ = 1, 2 do
      if left > 0 and math.random() < 0.5 then
        local sold = math.random(1, left)
        table.insert(mails, { sale = true, units = sold, price = price })
        real.sold, left = real.sold + sold, left - sold
      end
    end
  elseif math.random() < 0.5 then
    table.insert(mails, { sale = true, units = left, price = price })
    real.sold, left = real.sold + left, 0
  end
  if left == 0 then
    return
  end
  if math.random() < 0.7 then
    table.insert(cancels, auction.id)
    real.cancelled = real.cancelled + left
    local attachments, rest = {}, left
    while rest > 0 do
      table.insert(attachments, math.min(STACK, rest))
      rest = rest - math.min(STACK, rest)
    end
    table.insert(mails, { units = left, attachments = attachments })
  else
    table.insert(mails, { sale = true, units = left, price = price })
    real.sold = real.sold + left
  end
end

local function takeCancelled(sales, mail, number)
  local auto = math.random() < 0.5
  local remaining = mail.units
  for index, units in ipairs(mail.attachments) do
    sales:mailTaken(MAIN, {
      kind = "cancelled", name = "Silk Cloth", itemID = SILK_ID, link = SILK, quantity = units,
      signature = ("mail %d attachment %d"):format(number, index), inInbox = 1,
      mailUnits = auto and mail.units or remaining,
      mailTake = auto and ("loot %d"):format(number) or nil,
    })
    if not auto then
      sales:inboxChanged(function() return 0 end)
    end
    remaining = remaining - units
  end
  if auto then
    sales:inboxChanged(function() return 0 end)
  end
end

-- Runs one seed; returns nil when every posting reads true, else what
-- went wrong.
local function run(seed, mode)
  math.randomseed(seed)
  local sales, _, ports = support.newSales()
  local now = 1000000
  ports.clock.set(now)
  local truth, mails, cancels, nextID = {}, {}, {}, 1
  for kind = 1, math.random(2, 3) do
    local price = 10 * kind
    local commodity = mode == "commodities" or (mode == "mixed" and math.random() < 0.5)
    local auctions, stack
    if commodity then
      auctions, stack = 1, math.random(1, 4) * 10
    else
      auctions, stack = math.random(1, 3), math.random(1, 2) * 10
    end
    local posting = support.postNow(sales,
      support.post(MAIN, SILK_ID, "Silk Cloth", auctions * stack, price, { auctions = auctions }))
    posting.auctionIDs = {}
    local real = { posting = posting, sold = 0, cancelled = 0 }
    table.insert(truth, real)
    for _ = 1, auctions do
      table.insert(posting.auctionIDs, nextID)
      settleAuction({ id = nextID, units = stack }, commodity, price, mails, cancels, real)
      nextID = nextID + 1
    end
    now = now + 60
    ports.clock.set(now)
  end
  ports.clock.set(now + 3600)
  shuffle(cancels)
  for _, auctionID in ipairs(cancels) do
    sales:auctionCancelled(auctionID)
  end
  shuffle(mails)
  for number, mail in ipairs(mails) do
    if mail.sale then
      support.collect(sales, MAIN, support.saleMail("Silk Cloth", mail.units, mail.units * mail.price))
    else
      takeCancelled(sales, mail, number)
    end
  end
  for _, real in ipairs(truth) do
    local posting = real.posting
    if posting.sold ~= real.sold or posting.cancelled ~= real.cancelled then
      return ("seed %d: posting %d sold %d of %d, cancelled %d of %d"):format(seed, posting.id, posting.sold,
        real.sold, posting.cancelled, real.cancelled)
    end
  end
  return nil
end

describe("cancelled mail against what really happened", function()
  for _, mode in ipairs({ "items", "commodities", "mixed" }) do
    it("settles every posting as it went, with " .. mode, function()
      local wrong = {}
      for seed = 1, SEEDS do
        local failure = run(seed, mode)
        if failure then
          table.insert(wrong, failure)
        end
      end
      assert.are.same({}, wrong)
    end)
  end
end)
