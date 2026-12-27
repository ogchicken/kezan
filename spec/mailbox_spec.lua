-- What the in-game layer tells the sales record of the inbox (Game/Sales.lua),
-- on a client made up of the few mail functions it reads: the core reads from
-- it which of several stacks alike has gone (Core/Takes.lua).

local support = require("spec.support.tracker")

local SILK_ID, NAME = 4306, "Silk Cloth"

describe("an inbox update", function()
  -- The mails there, as units of an expired auction; and how many the inbox has.
  local shown, total, calls, handlers, setOpen

  before_each(function()
    shown, total, calls, handlers = { 10, 5 }, 2, {}, {}
    local ns = support.loadCore()
    ns.on = function(event, handler) handlers[event] = handler end
    ns.onWindow = function(handler)
      setOpen = function(isOpen) handler("mail", isOpen) end
    end
    ns.onMoneyChange = function() end
    ns.isSecret = function() return false end
    ns.characterKey = function() return "Farmer-Realm" end
    local client = setmetatable({
      AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s",
      GetInboxNumItems = function() return #shown, total end,
      GetInboxHeaderInfo = function(index)
        return nil, nil, "Auction House", "Auction expired: " .. NAME, 0, 0, 29, shown[index] and 1
      end,
      GetInboxItem = function(index, slot)
        if slot == 1 then
          return NAME, SILK_ID, 1, shown[index], 1
        end
      end,
    }, { __index = _G })
    client._G = client
    setfenv(assert(loadfile("Game/Sales.lua")), client)("Kezan", ns)
    ns.sales = {
      invoiceRead = function() end,
      inboxChanged = function(_, _, character, mails)
        table.insert(calls, { "changed", character, mails and #mails or "none" })
        return {}
      end,
      inboxSeen = function(_, character, mails, isPartial)
        table.insert(calls, { "seen", character, #mails, isPartial })
      end,
    }
  end)

  it("tells which mails are left before they are noted as seen", function()
    setOpen(true)
    handlers.MAIL_INBOX_UPDATE()
    assert.are.same({ { "changed", "Farmer-Realm", 2 }, { "seen", "Farmer-Realm", 2, false } }, calls)
  end)

  it("doesn't when there are more than it shows, or the mailbox is closed", function()
    setOpen(true)
    total = 3
    handlers.MAIL_INBOX_UPDATE()
    setOpen(false)
    total = 2
    handlers.MAIL_INBOX_UPDATE()
    assert.are.same({
      { "changed", "Farmer-Realm", "none" }, { "seen", "Farmer-Realm", 2, true }, { "changed", "Farmer-Realm", "none" },
    }, calls)
  end)
end)
