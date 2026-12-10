-- In-game layer: the session commands of /kz. Each calls the tracker and
-- prints the result, or the reason the tracker refused it. The frame's
-- buttons run the same commands through ns.sessionCommands.

local _, ns = ...

-- ns.sessionCommands[name](), name as in the tracker's frame figures
-- (`commands`): runs the command, prints what happened and returns true,
-- or prints the tracker's reason and returns nil.
ns.sessionCommands = {}

local function sessionCommand(name, help, run)
  ns.sessionCommands[name] = run
  ns.addCommand(name, help, run)
end

sessionCommand("start", "start a session", function()
  local ok, reason = ns.tracker:start(ns.currentZone())
  ns.print(ok and "Session started." or reason)
  return ok
end)

sessionCommand("pause", "pause the session; loot while paused doesn't count", function()
  local ok, reason = ns.tracker:pause()
  ns.print(ok and "Session paused." or reason)
  return ok
end)

sessionCommand("resume", "resume the paused session", function()
  local ok, reason = ns.tracker:resume()
  ns.print(ok and "Session resumed." or reason)
  return ok
end)

-- Stops the session, prints what it earned, rebuilds the History list or
-- the Zones table if the main window shows it, and opens the main window
-- on the session's detail (History.lua). Returns true, or prints the tracker's reason and
-- returns nil. /kz stop and the frame's confirmed Stop both run it.
function ns.stopSessionAndShowDetail()
  local stopped, reason = ns.tracker:stop()
  if not stopped then
    ns.print(reason)
    return nil
  end
  ns.refreshHistory()
  ns.refreshZones()
  ns.print(("Session stopped after %s of active time."):format(ns.activeTimeText(stopped.activeTime)))
  print(("  Raw gold %s, looted item value %s, total %s: GPH %s, net GPH %s."):format(
    GetMoneyString(stopped.rawGold), GetMoneyString(stopped.lootedItemValue),
    GetMoneyString(stopped.total), GetMoneyString(stopped.gph), ns.signedMoneyText(stopped.netGph)))
  ns.openSessionDetail(stopped)
  return true
end

sessionCommand("stop", "stop the session and show what it earned", ns.stopSessionAndShowDetail)

ns.addCommand("last", "show your latest session's detail again", function()
  local detail, reason = ns.tracker:latestDetail()
  if detail then
    ns.openSessionDetail(detail)
  else
    ns.print(reason)
  end
end)
