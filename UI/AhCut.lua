-- In-game layer: the auction house cut in chat. /kz cut shows and sets the
-- share of a sale the auction house keeps, which AH values are taken net
-- of; and a player who never chose one is told once, after stopping a
-- session with AH-priced items, that its GPH counts them before the cut.
-- The tracker keeps the cut and that the line was said (Core/Tracker.lua).
--
-- For other modules:
--   ns.setAhCut(percent) keeps the cut, re-values the running session and
--     shows it: true, or nil and a reason. /kz cut and the settings both
--     go through it.
--   ns.sayAhCutOnce(detail) says the line about the cut, given the detail
--     of a session just stopped, when it is due.

local _, ns = ...

function ns.setAhCut(percent)
  local ok, reason = ns.tracker:setAhCut(percent)
  if ok then
    ns.refreshSessionSection()
  end
  return ok, reason
end

function ns.sayAhCutOnce(detail)
  if ns.tracker:ahCutHintDue(detail) then
    ns.print("GPH counts AH values before the auction house takes its cut. /kz cut 5 takes 5% off them;"
      .. " /kz cut 0 keeps them as they are.")
  end
end

local function printCut()
  local cut, planCut = ns.tracker:ahCut(), ns.tracker:planCut()
  if cut ~= planCut then
    ns.print(("AH values count in full, as you set no auction house cut. Only the advice on what to do with an item"
      .. " counts one, of %d%%. /kz cut 5 takes 5%% off everywhere, /kz cut 0 nowhere."):format(planCut))
  elseif cut == 0 then
    ns.print("AH values count in full, with no auction house cut taken off. /kz cut 5 takes 5% off.")
  else
    ns.print(("AH values count with the auction house's cut of %d%% taken off. /kz cut 0 counts them in full.")
      :format(cut))
  end
end

ns.addCommand("cut", "show or set the auction house's cut, such as /kz cut 5; /kz cut 0 takes none off", function(rest)
  if rest ~= "" then
    local ok, reason = ns.setAhCut(tonumber(rest:match("^(%d+)%s*%%?$")))
    if not ok then
      ns.print(reason)
      return
    end
  end
  printCut()
end)
