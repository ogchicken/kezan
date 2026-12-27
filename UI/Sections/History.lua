-- In-game layer: the History section of the main window. It has two views,
-- sibling frames of the section's pane, one shown at a time:
-- - the list view shows tracker:history(), every stopped session, newest
--   first, each a row of a table or, in a design that has them so
--   (UI/Design.lua, `sessions`), a card: of every character, or
--   of the logged-in one alone, as a row of choice buttons above it
--   picks, as the Zones section's do, and of those only the sessions the
--   filter box finds by note, start zone or character
--   (SessionNote.matches). The choices are not saved: the list opens on
--   all characters, unfiltered, after a reload;
-- - the detail view shows one session's detail from the tracker
--   (tracker:sessionDetail, tracker:stop or tracker:latestDetail) in the
--   session detail view (UI/SessionDetail.lua), under a line with a Back
--   button, whose session it is and when it was played. The window's title
--   says where it started and its active time, and has the Copy, Re-price
--   and Delete buttons. Back returns to the list, or to the section the
--   detail was opened from, such as Raids.
-- It reads nothing but the tracker's calls.
--
-- Delete asks for confirmation first, in a dialog as Re-price does, naming
-- the session's character and start time and what deleting it removes.
-- Confirming asks the tracker to delete the session and goes back as Back
-- does, the list rebuilt; a refusal prints the tracker's reason. The
-- dialog goes away whenever the detail view hides (Back, another section,
-- Escape or the close button) or shows another session.
--
-- "Delete old...", beside the list, deletes many at once: its menu has
-- OLDER_THAN, each with how many of the sessions the list shows, by the
-- scope and filter chosen, were started before then. It asks first as well,
-- naming how many, whose and from before which day, and deletes just those
-- it counted, whatever stops meanwhile. There is no "clear all".
--
-- Re-price asks for confirmation in a dialog, then asks the tracker to
-- re-price the session at today's item values and settings (the Item
-- values settings and item rules now) and shows its new detail, marked
-- with when it was re-priced; the list and the Zones table follow. Items
-- the client has not loaded yet keep their values, and the chat says how
-- many.
--
-- Copy opens the session detail view's copy box over the detail view.
--
-- When any of a session's loot was posted at the auction house, the detail
-- also shows what it sold for, under the figures, and each item row how
-- many of it sold: UI/Sections/Sales.lua adds them (ns.addSalesToDetail, and a
-- session detail block).
--
-- The list is rebuilt whenever the pane is shown (the section selected or
-- the window opened) and, while it is, whenever a session stops or
-- anything else becomes of one, whichever view is shown. The detail is read
-- again then too, and when what it tells of the session changes though the
-- session doesn't: today's values, which item info arriving can change,
-- what of its loot sold, left the bags or is still held, or the name of one
-- of its mobs (Game/Changes.lua). With its session gone, the list shows.
--
-- List rows are buttons that keep their history row in `row.entry`;
-- clicking one asks the tracker for that session's detail and shows it,
-- and hovering one shows its start zone, start time, figures and note in full. The
-- cells are compact: money without its smaller coins (ns.shortMoneyText),
-- and the start time without the year in the current year. A session's
-- picture is that of the item it earned most by. A session with a note has a
-- taller row, the note under its start zone. A card has the session's net GPH
-- against what was usual there too (tracker:usualHere).
--
-- For other modules:
--   ns.openSessionDetail(detail, from) opens the main window on History,
--     showing a session detail as the tracker gives it. `from`, a section
--     id such as "raids", is where Back returns; Back returns to the list
--     when it is nil, unless the same session is shown again, which keeps
--     where Back returned.
--   ns.openLinkedSession(key) opens the detail of the stopped session with
--     this key from a row of another view, where Back returns.
--   ns.shownStoredSession() is the detail of the stopped session on screen, or
--     nil.
--   ns.openOwnSession(id) does so for the logged-in character's session
--     with this id (StoredSession.id) wherever it is by now: the current
--     one in the Session section, a stopped one here. No view shows one set
--     aside, so for that, and for one that is gone, it says so in chat.

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local ROW_HEIGHT = ListView.ROW_HEIGHT
-- A row with a note: its cells, then the note under them.
local NOTE_ROW_HEIGHT = ROW_HEIGHT + 14
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 24
local SECTION_GAP = 10
local FILTER_WIDTH = 190
local FILTER_HEIGHT = 20
-- A card, one with a note, and what is between two.
local CARD_HEIGHT, NOTE_CARD_HEIGHT, CARD_GAP = 50, 64, 6
local CARD_ICON = 32

-- Rebuilding the list keeps its scroll position, so that Back returns to
-- the list where the player was.
local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- The money of a session with a price to check is in the warning tone, with
-- a mark after its net GPH.
local function moneyTone(field)
  return function(row)
    return row.doubtful and "warning" or ns.moneyTone(row[field])
  end
end

-- The list's columns, left to right: heading, width, justification and how
-- a history row's cell reads. A session stored before spending was
-- counted has no net GPH, which reads "—".
local LIST_COLUMNS = {
  {
    heading = "Started", width = 66, justify = "LEFT",
    text = function(row) return ns.shortTimestampText(row.startedAt) end,
  },
  {
    heading = "Character", width = 76, justify = "LEFT",
    text = function(row) return ns.characterText(row.character) end,
  },
  {
    heading = "Start zone", width = 126, justify = "LEFT",
    text = function(row) return ns.startZoneText(row.startZone) end,
    icon = function(row) return ListView.itemIcon(ns.tracker:topItem(row.key)) end,
  },
  {
    heading = "Active", width = 48, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
  },
  {
    heading = "Total", width = 64, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.total) end,
    tone = moneyTone("total"),
  },
  {
    heading = "GPH", width = 64, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.gph) end,
    tone = moneyTone("gph"),
  },
  {
    heading = "Net GPH", width = 64, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.netGph) .. (row.doubtful and ns.CHECK_MARK or "") end,
    tone = moneyTone("netGph"),
    -- One absurd price would leave every other session a bar too short to see.
    barValue = function(row) return not row.doubtful and row.netGph or nil end,
  },
}
-- The ages "Delete old..." offers, in days.
local OLDER_THAN = {
  { days = 30, label = "30 days" },
  { days = 90, label = "90 days" },
  { days = 180, label = "6 months" },
  { days = 365, label = "a year" },
}

-- The note goes under this column, to the row's right end, past its picture.
local ZONE_COLUMN, NOTE_INDENT = 3, 22

-- The list's scopes, in button order: which history rows each keeps, and
-- what the list says with none.
local SCOPES = {
  {
    id = "character", label = "This character",
    keeps = function(row) return row.character == ns.tracker.character end,
    empty = "No sessions on this character yet.",
  },
  {
    id = "all", label = "All characters",
    keeps = function() return true end,
    empty = "No sessions yet. Press Start on the frame, or type /kz start where you farm.",
  },
}

local pane -- the section's pane, built when it is first shown
local listView, filterBox
-- The two ways the list is shown, by their name in a design's `sessions`:
-- { frame, scrollBox, empty }.
local lists = {}
-- The choice of scope, and the scope chosen: "all" until the player picks
-- another, until the UI reloads.
local scopeRow
local scope = "all"
-- The detail view, and its session detail view (UI/SessionDetail.lua).
local detailView, sessionDetail
local playedText -- whose session it is and when, beside Back
local actions = {} -- the detail's buttons, left to right
local listActions = {} -- the list's
-- The session detail on screen, nil while the list is shown.
local shownDetail
-- The section Back returns to, or nil for the list.
local backSection
-- The design the list was last built in: its rows are placed for that one.
local builtIn
-- The history rows the list shows.
local shownRows = {}

local function listShown()
  return ns.design().sessions or "table"
end

-- Rebuilds the list from the history, keeping the rows of the scope
-- chosen that the filter finds. `startAtTop` drops the scroll position,
-- for a new scope or filter.
local function rebuildList(startAtTop)
  local chosen
  for _, entry in ipairs(SCOPES) do
    if entry.id == scope then
      chosen = entry
    end
  end
  scopeRow:SetChoice(scope)
  local query = filterBox:GetText()
  local inScope, rows = 0, {}
  for _, row in ipairs(ns.tracker:history()) do
    if chosen.keeps(row) then
      inScope = inScope + 1
      if ns.SessionNote.matches(row, query, ns.characterText(row.character)) then
        table.insert(rows, row)
      end
    end
  end
  for name, list in pairs(lists) do
    list.frame:SetShown(name == listShown())
  end
  builtIn = ns.design()
  shownRows = rows
  if listView:IsShown() then
    ns.placeActions(listActions)
  end
  local list = lists[listShown()]
  ListView.compare(LIST_COLUMNS, rows)
  list.scrollBox:SetDataProvider(CreateDataProvider(rows), not startAtTop and RETAIN_SCROLL or nil)
  list.empty:SetText(inScope > 0 and "No sessions match the filter." or chosen.empty)
  list.empty:SetShown(#rows == 0)
end

local function showList()
  ns.clearTrail()
  shownDetail = nil
  backSection = nil
  detailView:Hide()
  listView:Show()
  ns.setMainWindowTitle("history", nil)
  ns.placeActions(listActions)
  -- The design may have been changed while the detail was shown.
  if builtIn ~= ns.design() then
    rebuildList(true)
  end
end

-- Back: to the view a link to the detail was followed from (UI/Trail.lua),
-- else to the section it was opened from, else to the list.
local function goBack()
  if ns.goBack() then
    return
  end
  local section = backSection
  showList()
  if section then
    ns.openMainWindow(section)
  end
end

-- keepScroll: the detail is the one shown, read again.
local function showDetail(detail, keepScroll)
  ns.addSalesToDetail(detail)
  ns.addOutcomesToDetail(detail)
  -- A Re-price or Delete question asked of another session is dropped
  -- with it, so that it never acts on a session no longer on screen.
  if not shownDetail or shownDetail.key ~= detail.key then
    ns.withdrawQuestion("repriceSession")
    ns.withdrawQuestion("deleteSession")
  end
  shownDetail = detail
  listView:Hide()
  detailView:Show()
  sessionDetail:show(detail, keepScroll)
  playedText:SetText(("%s, %s"):format(ns.characterText(detail.character),
    ns.playedText(detail.startedAt, detail.stoppedAt)))
  ns.setMainWindowTitle("history", ns.startZoneText(detail.startZone), nil, nil, ns.activeTimeText(detail.activeTime))
  ns.placeActions(actions)
end

-- Re-prices the stopped session with this key once the player confirms; its
-- detail, if it is still on screen, follows.
local function reprice(key)
  local detail, result = ns.tracker:reprice(key)
  if not detail then
    ns.print(result)
    return
  end
  ns.print("Session re-priced at today's item values and settings.")
  if result > 0 then
    ns.print(result == 1 and "1 item is still loading; its value was kept."
      or ("%d items are still loading; their values were kept."):format(result))
  end
end

-- Deletes the stopped session with this key once the player confirms, and
-- goes back from its detail if it is still on screen.
local function deleteSession(key)
  local deleted, reason = ns.tracker:deleteSession(key)
  if not deleted then
    ns.print(reason)
  end
  if shownDetail and shownDetail.key == key then
    rebuildList()
    goBack()
  end
end

local function askDelete()
  local key = shownDetail.key
  ns.ask({
    id = "deleteSession", accept = "Delete", title = "Delete this session?",
    text = ("%s's, started %s. It leaves the history, Records and every table made from it, such as Zones, Dungeons,"
      .. " Mobs and Items. This can't be undone."):format(ns.characterText(shownDetail.character),
      ns.timestampText(shownDetail.startedAt)),
    run = function()
      deleteSession(key)
    end,
  })
end

-- The start of the day `days` before today.
local function dayStart(days)
  local today = date("*t", ns.now())
  return time({ year = today.year, month = today.month, day = today.day - days, hour = 0 })
end

-- The keys of the sessions the list shows that were started before `before`.
local function shownBefore(before)
  local keys = {}
  for _, row in ipairs(shownRows) do
    if row.startedAt < before then
      table.insert(keys, row.key)
    end
  end
  return keys
end

local function askDeleteOld(keys, before)
  local whose = scope == "all" and "of all characters" or "of " .. ns.characterText(ns.tracker.character)
  local filter = ns.SessionNote.normalize(filterBox:GetText())
  local count = ns.countText(#keys, "session")
  ns.ask({
    id = "deleteOldSessions", accept = "Delete", title = ("Delete %s?"):format(count),
    text = ("Those %s started before %s%s. They leave the history, Records and every table made from it, such as"
      .. " Zones, Dungeons, Mobs and Items. Your sales, the ledger and net worth stay. This can't be undone."):format(
      whose, ns.dayText(before), filter and (", as the filter \"%s\" finds them"):format(filter) or ""),
    run = function()
      ns.print(("%s deleted."):format(ns.countText(ns.tracker:deleteSessions(keys), "session")))
    end,
  })
end

local function openDeleteMenu(owner)
  GameTooltip:Hide()
  MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
    rootDescription:CreateTitle("Delete the sessions listed from more than")
    for _, age in ipairs(OLDER_THAN) do
      local before = dayStart(age.days)
      local keys = shownBefore(before)
      rootDescription:CreateButton(("%s ago (%s)"):format(age.label, ns.countText(#keys, "session")), function()
        askDeleteOld(keys, before)
      end):SetEnabled(#keys > 0)
    end
  end)
end

local function askReprice()
  local key = shownDetail.key
  ns.ask({
    id = "repriceSession", accept = "Re-price", title = "Re-price this session?",
    text = "Its items count at today's item values, settings and value of a Real. Its values from when it stopped"
      .. " are replaced. Raw gold, spending and quantities don't change.",
    run = function()
      reprice(key)
    end,
  })
end

local function openRow(row)
  local detail, reason = ns.tracker:sessionDetail(row.entry.key)
  if detail then
    ns.clearTrail()
    backSection = nil
    showDetail(detail)
  else
    ns.print(reason)
    rebuildList()
  end
end

local function showRowTooltip(row)
  local shown = row.entry
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(ns.startZoneText(shown.startZone))
  GameTooltip:AddLine(("%s, started %s"):format(
    ns.characterText(shown.character), ns.timestampText(shown.startedAt)), 1, 1, 1)
  for _, figure in ipairs({ { "Total", shown.total }, { "GPH", shown.gph }, { "Net GPH", shown.netGph } }) do
    GameTooltip:AddDoubleLine(figure[1], ns.signedMoneyText(figure[2]), 1, 0.82, 0, 1, 1, 1)
  end
  ns.addSessionCheckLine(GameTooltip, shown)
  if shown.note then
    GameTooltip:AddLine(shown.note, 1, 1, 1, true)
  end
  GameTooltip:AddLine("Click for the session's detail.", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local function setRowScripts(row)
  row:SetScript("OnClick", openRow)
  row:SetScript("OnEnter", showRowTooltip)
  row:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- Fills a row of the table from a history row. The ScrollBox recycles row
-- frames, so a frame gets its cells and scripts the first time it is used.
-- The cells sit in a band along the row's top, the note under them.
local function initTableRow(row, entry)
  if not row.cells then
    row.band = CreateFrame("Frame", nil, row)
    row.band:SetPoint("TOPLEFT")
    row.band:SetPoint("TOPRIGHT")
    row.band:SetHeight(ROW_HEIGHT)
    row.cells = ListView.cells(row.band, LIST_COLUMNS)
    row.note = ns.text(row, "dim")
    row.note:SetPoint("TOPRIGHT", row.band, "BOTTOMRIGHT")
    row.note:SetJustifyH("LEFT")
    row.note:SetWordWrap(false)
    ns.addRowHighlight(row)
    setRowScripts(row)
  end
  row.entry = entry
  ListView.fill(row.cells, LIST_COLUMNS, entry)
  row.note:SetPoint("TOPLEFT", row.band, "BOTTOMLEFT", ListView.place(LIST_COLUMNS)[ZONE_COLUMN].x + NOTE_INDENT, 2)
  row.note:SetText(entry.note or "")
  row.note:SetShown(entry.note ~= nil)
end

local function tableRowHeight(entry)
  return entry.note and NOTE_ROW_HEIGHT or ROW_HEIGHT
end

-- How a session's net GPH stands against what was usual there, and the tone
-- it is read in.
local function standingText(entry)
  if ns.Raid.isRaidNight(entry) then
    return "Raid night", "dim"
  end
  if entry.doubtful then
    return "Price to check", "warning"
  end
  local usual = ns.tracker:usualHere(entry)
  if not usual or not usual.change then
    return "", "dim"
  end
  return ("%s on usual"):format(ns.TodayValues.percentText(usual.change)), usual.tone or "value"
end

local function buildCard(card)
  local ground, edge = ns.panel(card, "card")
  ground:around(card, 0, 0, 0, -CARD_GAP)
  edge:around(card, 0, 0, 0, -CARD_GAP)
  local light = ns.Art.nine(card, "HIGHLIGHT")
  light:around(card, 0, 0, 0, -CARD_GAP)
  ns.onDesign(function()
    light:set("Round", { color = ns.color("hover") })
  end)
  card.icon = card:CreateTexture(nil, "ARTWORK")
  card.icon:SetSize(CARD_ICON, CARD_ICON)
  card.icon:SetPoint("LEFT", 10, CARD_GAP / 2)
  card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local function text(role, justify, y)
    local made = ns.text(card, role)
    made:SetJustifyH(justify)
    made:SetWordWrap(false)
    if justify == "LEFT" then
      made:SetPoint("LEFT", card, "TOPLEFT", CARD_ICON + 20, y)
    else
      made:SetPoint("RIGHT", card, "TOPRIGHT", -12, y)
    end
    return made
  end
  card.zone, card.played, card.note = text("figure", "LEFT", -16), text("dim", "LEFT", -34), text("value", "LEFT", -49)
  card.rate, card.net = text("figure", "RIGHT", -16), text("dim", "RIGHT", -34)
  card.standing = ns.text(card, "value")
  card.standing:SetPoint("RIGHT", card.net, "LEFT", -8, 0)
  card.zone:SetPoint("RIGHT", card.rate, "LEFT", -10, 0)
  card.note:SetPoint("RIGHT", card, "TOPRIGHT", -12, -49)
  setRowScripts(card)
end

-- Fills a card from a history row.
local function initCard(card, entry)
  if not card.icon then
    buildCard(card)
  end
  card.entry = entry
  local link = ns.tracker:topItem(entry.key)
  card.icon:SetTexture(ListView.itemIcon(link) or "Interface\\Icons\\INV_Misc_Coin_01")
  card.zone:SetText(ns.startZoneText(entry.startZone))
  card.played:SetText(("%s, %s active, %s"):format(ns.shortTimestampText(entry.startedAt),
    ns.activeTimeText(entry.activeTime), ns.characterText(entry.character)))
  card.note:SetText(entry.note or "")
  card.rate:SetText(("%s|cff999999 net GPH|r"):format(ns.shortMoneyText(entry.netGph)))
  card.rate:SetTone(ns.moneyTone(entry.netGph))
  card.net:SetText(("%s net"):format(ns.shortMoneyText(entry.net)))
  card.net:SetTone(ns.moneyTone(entry.net, "dim"))
  local standing, tone = standingText(entry)
  card.standing:SetText(standing)
  card.standing:SetTone(tone)
  card.played:SetPoint("RIGHT", standing ~= "" and card.standing or card.net, "LEFT", -10, 0)
end

local function cardHeight(entry)
  return (entry.note and NOTE_CARD_HEIGHT or CARD_HEIGHT) + CARD_GAP
end

local function newList(name, top, initRow, rowHeight, isCards)
  local frame = CreateFrame("Frame", nil, listView)
  frame:SetPoint("TOPLEFT", 0, -BUTTON_HEIGHT - SECTION_GAP)
  frame:SetPoint("BOTTOMRIGHT")
  frame:Hide()
  lists[name] = {
    frame = frame,
    empty = ListView.emptyText(frame, "", -top),
    scrollBox = ListView.scrollList(frame, -top, initRow, rowHeight, isCards),
  }
  return frame
end

local function buildList()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  scopeRow = ns.choiceRow(listView, SCOPES, BUTTON_HEIGHT, function(id)
    scope = id
    rebuildList(true)
  end)
  scopeRow:SetPoint("TOPLEFT")

  local deleteOld = ns.button(listView, "normal", "Delete old...", openDeleteMenu)
  deleteOld:SetSize(96, BUTTON_HEIGHT)
  listActions = { deleteOld }
  -- Another section, or the window closed, drops its question.
  listView:SetScript("OnHide", function()
    ns.withdrawQuestion("deleteOldSessions")
  end)

  filterBox = ns.inputBox(listView, "SearchBoxTemplate")
  filterBox:SetSize(FILTER_WIDTH, FILTER_HEIGHT)
  filterBox:SetPoint("TOPRIGHT", -8, -(BUTTON_HEIGHT - FILTER_HEIGHT) / 2)
  filterBox:SetMaxLetters(ns.SessionNote.MAX_CHARACTERS)
  filterBox.Instructions:SetText("Zone, character or note")
  -- The template shows its instructions and clear button as the text
  -- changes; the list follows.
  filterBox:HookScript("OnTextChanged", function()
    if lists.table then
      rebuildList(true)
    end
  end)

  ListView.headings(newList("table", HEADING_HEIGHT, initTableRow, tableRowHeight), LIST_COLUMNS, 0)
  newList("cards", 0, initCard, cardHeight, true)
  ns.onDesign(function()
    if pane:IsVisible() and listView:IsShown() then
      rebuildList(true)
    end
  end)
end

local function buildDetail()
  detailView = CreateFrame("Frame", nil, pane)
  detailView:SetAllPoints()
  detailView:Hide()

  local back = ns.button(detailView, "normal", "Back", goBack)
  back:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  back:SetPoint("TOPLEFT")
  playedText = ns.text(detailView, "value")
  playedText:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)
  playedText:SetPoint("RIGHT", detailView, "TOPRIGHT", 0, -BUTTON_HEIGHT / 2)
  playedText:SetJustifyH("LEFT")
  playedText:SetWordWrap(false)

  local copy = ns.button(detailView, "normal", "Copy", function()
    sessionDetail:copy()
  end)
  copy:SetSize(56, BUTTON_HEIGHT)
  local repriceButton = ns.button(detailView, "normal", "Re-price", askReprice)
  repriceButton:SetSize(72, BUTTON_HEIGHT)
  repriceButton:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Re-price")
    GameTooltip:AddLine("Value this session's items, consumables used and Reals again at today's item values"
      .. " and value of a Real, with your Item values settings and item rules as they are now. Raw gold,"
      .. " spending and quantities don't change.",
      1, 1, 1, true)
    GameTooltip:Show()
  end)
  repriceButton:HookScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  local delete = ns.button(detailView, "normal", "Delete", askDelete)
  delete:SetSize(64, BUTTON_HEIGHT)
  actions = { copy, repriceButton, delete }
  ns.onDesign(function()
    if shownDetail and detailView:IsVisible() then
      ns.placeActions(actions)
    end
  end)

  -- Hiding the view, or the window or pane around it, drops the Delete and
  -- Re-price questions, so that neither is still up when the detail is
  -- next shown.
  detailView:SetScript("OnHide", function()
    ns.withdrawQuestion("deleteSession")
    ns.withdrawQuestion("repriceSession")
  end)

  sessionDetail = ns.SessionDetail.new(detailView, -BUTTON_HEIGHT - SECTION_GAP)
end

-- Reads the detail shown again; the list shows when its session is gone.
local function rereadDetail()
  if not shownDetail then
    return
  end
  local detail = ns.tracker:sessionDetail(shownDetail.key)
  if detail then
    showDetail(detail, true)
  else
    showList()
  end
end

ns.onChange(function(changes)
  if not pane or not pane:IsVisible() then
    return
  end
  if changes.sessions then
    rebuildList()
  end
  if changes.sessions or changes.values or changes.sales or changes.outcomes or changes.holdings
    or changes.info or changes.names then
    rereadDetail()
  end
end)

function ns.shownStoredSession()
  return detailView ~= nil and detailView:IsVisible() and shownDetail or nil
end

function ns.openSessionDetail(detail, from)
  local sameSession = shownDetail ~= nil and shownDetail.key == detail.key
  ns.openMainWindow("history")
  -- Leaving another section keeps a note being typed there, which may be
  -- this session's (UI/SessionDetail.lua).
  detail = ns.tracker:sessionDetail(detail.key) or detail
  if from or not sameSession then
    ns.clearTrail()
    backSection = from
  end
  showDetail(detail)
end

function ns.openLinkedSession(key)
  local detail, reason = ns.tracker:sessionDetail(key)
  if not detail then
    ns.print(reason)
    return
  end
  ns.followLink(function()
    ns.openSessionDetail(detail)
  end)
end

function ns.openOwnSession(id)
  local place, key = ns.tracker:sessionPlace(id)
  if place == "stopped" then
    ns.openLinkedSession(key)
  elseif place == "current" then
    ns.followLink(function()
      ns.openMainWindow("session")
    end)
  elseif place == "aside" then
    ns.print(("Your %s is set aside: /kz back returns to it."):format(ns.SetAside.name(ns.tracker:sessionAside())))
  else
    ns.print("That session is gone.")
  end
end

-- Returning here by Back opens the same session's detail again, or the
-- list when that was shown or the session was deleted meanwhile.
ns.addTrailPlace("history", function()
  local key, from = shownDetail and shownDetail.key, backSection
  return function()
    local detail = key and ns.tracker:sessionDetail(key)
    if detail then
      ns.openSessionDetail(detail, from)
    else
      ns.openMainWindow("history")
      showList()
    end
  end
end)

ns.addMainWindowSection("history", "History", function(builtPane)
  pane = builtPane
  buildList()
  buildDetail()
  pane:SetScript("OnShow", function()
    rebuildList()
    rereadDetail()
  end)
end)
