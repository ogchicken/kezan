-- In-game layer: what waits in the mail (Core/Reminders.lua). While the
-- player has the mailbox open it reads when each mail runs out and what it
-- holds, and at login it adds to Kezan's one chat line
-- (Game/Lifecycle.lua), when there is something to say, which characters
-- have auctions that ended or mail that runs out. It takes nothing and
-- opens no mail.
--
-- For other modules:
--   ns.isLoginReminderOn() says whether it does, as it does by
--     default; ns.setLoginReminder(on) keeps the choice, in
--     KezanDB.loginReminder.

local _, ns = ...

local isSecret = ns.isSecret

function ns.isLoginReminderOn()
  return ns.db.loginReminder ~= false
end

function ns.setLoginReminder(on)
  ns.db.loginReminder = on and true or false
end

-- When the mailbox was opened, or nil while it is closed.
local openedAt

-- The mail at `index`, as Reminders.lookedAt takes it; `holds` is nil when
-- the client doesn't give what it holds, or gives it secret.
local function mailAt(index)
  local ok, _, _, _, _, money, _, daysLeft, itemCount = pcall(GetInboxHeaderInfo, index)
  if not ok or isSecret(money) or isSecret(itemCount) or isSecret(daysLeft) then
    return {}
  end
  if type(money) ~= "number" then
    return {}
  end
  return { holds = money > 0 or (type(itemCount) == "number" and itemCount > 0), daysLeft = daysLeft }
end

local function readMailbox()
  if not openedAt or not ns.db or type(GetInboxNumItems) ~= "function" or type(GetInboxHeaderInfo) ~= "function" then
    return
  end
  local ok, numItems = pcall(GetInboxNumItems)
  if not ok or isSecret(numItems) or type(numItems) ~= "number" then
    return
  end
  local mails = {}
  for index = 1, numItems do
    mails[index] = mailAt(index)
  end
  ns.Reminders.lookedAt(ns.db, ns.characterKey(), mails, openedAt, ns.now())
end

ns.onWindow(function(window, isOpen)
  if window == "mail" then
    openedAt = isOpen and ns.now() or nil
  end
end)
ns.on("MAIL_INBOX_UPDATE", readMailbox)

ns.addLoginText(function()
  if not ns.sales or not ns.isLoginReminderOn() then
    return nil
  end
  local now = ns.now()
  local waiting = ns.Reminders.waiting(ns.db, ns.sales:awaitingMail(), ns.ledger:leftOut(), now)
  return ns.Reminders.line(waiting, now, ns.characterText)
end)
