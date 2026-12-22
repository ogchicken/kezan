-- The departures watch against what really happened: stacks of one item
-- sold, bought back, deleted, disenchanted, mailed or traded in quick
-- succession, some of it refused. The server answers in order, and each bag
-- update tells of as many answers as chance has it, while more is still
-- being done.
local trackerSupport = require("spec.support.tracker")

local Departures = trackerSupport.loadCore().Departures
local ITEM = 14047
local SEEDS = 1000

-- What can be done together, by the window it is done at. Only what is
-- deleted or disenchanted is never refused.
local ACTS = {
  merchant = { "vendored", "boughtBack", "destroyed", "disenchanted" },
  mail = { "mailed", "sent", "destroyed" },
  trade = { "traded", "destroyed" },
}
local WINDOW = {
  vendored = "merchant", mailed = "mail", sent = "mail", traded = "trade", destroyed = "merchant",
  disenchanted = "merchant",
}
local CAN_FAIL = { vendored = true, boughtBack = true, mailed = true, sent = true, traded = true }

local function pick(list)
  return list[math.random(#list)]
end

-- The units per kind of some acts, a buyback as a sale undone, as text.
local function kindsText(units)
  local parts = {}
  for kind, count in pairs(units) do
    if count ~= 0 then
      table.insert(parts, ("%s %d"):format(kind, count))
    end
  end
  table.sort(parts)
  return table.concat(parts, ", ")
end

local function add(units, kind, count)
  if kind == "boughtBack" then
    kind, count = "vendored", -count
  end
  units[kind] = (units[kind] or 0) + count
end

-- Whether the acts that may have been answered explain a change of the
-- count in one way only, by the units of each kind.
local function isDetermined(waiting, change)
  local found
  for set = 0, 2 ^ #waiting - 1 do
    local units, sum = {}, 0
    for index, act in ipairs(waiting) do
      if math.floor(set / 2 ^ (index - 1)) % 2 == 1 then
        add(units, act.kind, act.units)
        sum = sum + (act.kind == "boughtBack" and -act.units or act.units)
      end
    end
    if sum == change then
      local text = kindsText(units)
      if found and found ~= text then
        return false
      end
      found = text
    end
  end
  return true
end

-- Plays one seed. kinds: what is done; canFail: whether some is refused.
-- Returns what happened and what the watch told, as text, whether the
-- facts determined it, and the units of each by kind.
local function play(seed, kinds, window, canFail)
  math.randomseed(seed)
  local clock = trackerSupport.fakeClock(100)
  local watch = Departures.new({ clock = clock })
  local sizes = pick({ { 20, 20, 5 }, { 20, 7, 3 }, { 1, 2, 3, 4 }, { 1 } })
  watch:opened(window)
  local inBags, answered, sold = 1000, 0, {}
  local acts, truth, told, determined = {}, {}, {}, true
  watch:bagsCounted({ [ITEM] = inBags })
  local left = math.random(1, 7)
  while left > 0 or answered < #acts do
    if left > 0 and (answered == #acts or math.random() < 0.7) then
      left = left - 1
      local act = { kind = pick(kinds), units = pick(sizes) }
      if act.kind == "boughtBack" then
        -- Only what the merchant has shown as sold.
        act.units = #sold > 0 and table.remove(sold, math.random(#sold)) or nil
      elseif act.kind == "disenchanted" then
        act.units = 1
      end
      if act.units then
        act.isRefused = canFail and CAN_FAIL[act.kind] and math.random() < 0.25
        table.insert(acts, act)
        assert(watch:expect({ kind = act.kind, itemID = ITEM, units = act.units, slot = #acts }))
      end
    else
      local upTo, change = math.random(answered + 1, #acts), 0
      local waiting = {}
      for index, act in ipairs(acts) do
        if not act.isDone then
          table.insert(waiting, act)
        end
        if index > answered and index <= upTo and not act.isRefused then
          act.isDone = true
          add(truth, act.kind, act.units)
          change = change + (act.kind == "boughtBack" and -act.units or act.units)
          if act.kind == "vendored" then
            table.insert(sold, act.units)
          end
        end
      end
      answered, inBags = upTo, inBags - change
      determined = determined and isDetermined(waiting, change)
      for _, departure in ipairs(watch:bagsCounted({ [ITEM] = inBags })) do
        add(told, departure.hint.kind, departure.units)
      end
    end
  end
  return kindsText(truth), kindsText(told), determined, truth, told
end

describe("the departures watch against what really happened", function()
  it("tells of all that was done in one way, whatever was refused", function()
    for kind, window in pairs(WINDOW) do
      for seed = 1, SEEDS do
        local truth, told = play(seed, { kind }, window, true)
        assert.are.equal(truth, told, ("%s, seed %d"):format(kind, seed))
      end
    end
  end)

  it("tells of what is left of the sales bought back", function()
    for seed = 1, SEEDS do
      local truth, told = play(seed, { "vendored", "boughtBack" }, "merchant", true)
      assert.are.equal(truth, told, "seed " .. seed)
    end
  end)

  it("tells of each of several ways when the facts allow one answer", function()
    local count = 0
    for window, kinds in pairs(ACTS) do
      for seed = 1, SEEDS do
        local truth, told, isDetermined = play(seed, kinds, window, true)
        if isDetermined then
          count = count + 1
          assert.are.equal(truth, told, ("%s, seed %d"):format(window, seed))
        end
      end
    end
    assert.is_true(count > SEEDS)
  end)

  -- With a buyback, a sale's units can stand too high: it and a deletion
  -- told of in one update can leave the count as it was.
  it("never tells of more units than left in a way that nothing refused", function()
    for window, kinds in pairs({
      merchant = { "vendored", "destroyed", "disenchanted" }, mail = ACTS.mail, trade = ACTS.trade,
    }) do
      for seed = 1, SEEDS do
        local _, _, _, truth, told = play(seed, kinds, window, false)
        for kind, units in pairs(told) do
          assert.is_true(units <= (truth[kind] or 0), ("%s, seed %d: %s %d"):format(window, seed, kind, units))
        end
      end
    end
  end)
end)
