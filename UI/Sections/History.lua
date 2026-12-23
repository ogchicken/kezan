-- In-game layer: the History section of the main window. It has two views,
-- sibling frames of the section's pane, one shown at a time:
-- - the list view shows tracker:history(), every stopped session, newest
--   first, one row each in a ScrollBox list view: of every character, or
--   of the logged-in one alone, as a row of choice buttons above it
--   picks, as the Zones section's do, and of those only the sessions the
--   filter box finds by note, start zone or character
--   (SessionNote.matches). The choices are not saved: the list opens on
--   all characters, unfiltered, after a reload;
-- - the detail view shows one session's detail from the tracker
--   (tracker:sessionDetail, tracker:stop or tracker:latestDetail) in the
--   session detail view (UI/SessionDetail.lua), under a header with a Back
--   button, and Copy, Re-price and Delete buttons. Back returns to the
--   list, or to the section the detail was opened from, such as Raids.
-- It reads nothing but the tracker's calls.
--
-- Delete asks for confirmation first, in a dialog as Re-price does, naming
-- the session's character and start time and what deleting it removes.
-- Confirming asks the tracker to delete the session and goes back as Back
-- does, the list rebuilt; a refusal prints the tracker's reason. The
-- dialog goes away whenever the detail view hides (Back, another section,
-- Escape or the close button) or shows another session.
-- There is no "clear all".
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
-- and hovering one shows its start zone, start time and note in full. The
-- cells are compact, to fit the Net GPH column into the pane's 550
-- pixels: money without its smaller coins (ns.shortMoneyText), and the
-- start time without the year in the current year. A session with a note
-- has a taller row, the note under its start zone.
--
-- For other modules:
--   ns.openSessionDetail(detail, from) opens the main window on History,
--     showing a session detail as the tracker gives it. `from`, a section
--     id such as "raids", is where Back returns; Back returns to the list
--     when it is nil, unless the same session is shown again, which keeps
--     where Back returned.
--   ns.openLinkedSession(key) opens the detail of the stopped session with
--     this key from a row of another view, where Back returns.
--   ns.openOwnSession(id) does so for the logged-in character's session
--     with this id (StoredSession.id) wherever it is by now: the current
--     one in the Session section, a stopped one here. No view shows one set
--     aside, so for that, and for one that is gone, it says so in chat.

local _, ns = ...

local ListView = ns.ListView
local HEADING_HEIGHT = ListView.HEADING_HEIGHT
local ROW_HEIGHT = ListView.ROW_HEIGHT
-- A row with a note: its cells, then the note under them.
local NOTE_ROW_HEIGHT = ROW_HEIGHT + 12
local BUTTON_WIDTH = 80
local BUTTON_HEIGHT = 22
local SECTION_GAP = 8
local SCOPE_BUTTON_WIDTH = 120
local FILTER_WIDTH = 180
local FILTER_HEIGHT = 20

-- Rebuilding the list keeps its scroll position, so that Back returns to
-- the list where the player was.
local RETAIN_SCROLL = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition

-- The list's columns, left to right: heading, width, justification and how
-- a history row's cell reads. A session stored before spending was
-- counted has no net GPH, which reads "—".
local LIST_COLUMNS = {
  {
    heading = "Started", width = 66, justify = "LEFT",
    text = function(row) return ns.shortTimestampText(row.startedAt) end,
  },
  {
    heading = "Character", width = 80, justify = "LEFT",
    text = function(row) return ns.characterText(row.character) end,
  },
  {
    heading = "Start zone", width = 96, justify = "LEFT",
    text = function(row) return ns.startZoneText(row.startZone) end,
  },
  {
    heading = "Active", width = 48, justify = "RIGHT",
    text = function(row) return ns.activeTimeText(row.activeTime) end,
  },
  {
    heading = "Total", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.total) end,
  },
  {
    heading = "GPH", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.gph) end,
  },
  {
    heading = "Net GPH", width = 70, justify = "RIGHT",
    text = function(row) return ns.shortMoneyText(row.netGph) end,
  },
}
-- The note goes under the Start zone column, to the row's right end.
local NOTE_X = LIST_COLUMNS[1].width + LIST_COLUMNS[2].width + 2 * ListView.COLUMN_GAP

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

local pane -- the section's pane, built with the main window
local listView, listScrollBox, noSessions, filterBox
-- The list's scope buttons by scope id, and the scope chosen: "all" until
-- the player picks another, until the UI reloads.
local scopeButtons = {}
local scope = "all"
-- The detail view, and its session detail view (UI/SessionDetail.lua).
local detailView, sessionDetail
-- The session detail on screen, nil while the list is shown.
local shownDetail
-- The section Back returns to, or nil for the list.
local backSection

-- The tables' helpers, shared with the other sections (UI/ListView.lua).
local cells, headings = ListView.cells, ListView.headings
local scrollList, emptyText = ListView.scrollList, ListView.emptyText

-- Rebuilds the list from the history, keeping the rows of the scope
-- chosen that the filter finds. `startAtTop` drops the scroll position,
-- for a new scope or filter.
local function rebuildList(startAtTop)
  local chosen
  for _, entry in ipairs(SCOPES) do
    scopeButtons[entry.id]:SetSelected(entry.id == scope)
    if entry.id == scope then
      chosen = entry
    end
  end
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
  listScrollBox:SetDataProvider(CreateDataProvider(rows), not startAtTop and RETAIN_SCROLL or nil)
  noSessions:SetText(inScope > 0 and "No sessions match the filter." or chosen.empty)
  noSessions:SetShown(#rows == 0)
end

local function showList()
  ns.clearTrail()
  shownDetail = nil
  backSection = nil
  detailView:Hide()
  listView:Show()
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
    StaticPopup_Hide("KEZAN_REPRICE_SESSION")
    StaticPopup_Hide("KEZAN_DELETE_SESSION")
  end
  shownDetail = detail
  sessionDetail:show(detail, keepScroll)
  listView:Hide()
  detailView:Show()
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

-- The dialog's text names the session (%s, %s); its data is its key.
StaticPopupDialogs.KEZAN_DELETE_SESSION = {
  text = "Delete %s's session started %s? It leaves the history, Records and every table made from it, such as"
    .. " Zones, Dungeons, Mobs and Items. This can't be undone.",
  button1 = "Delete",
  button2 = "Cancel",
  OnAccept = function(_, key)
    deleteSession(key)
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

StaticPopupDialogs.KEZAN_REPRICE_SESSION = {
  text = "Re-price this session at today's item values, settings and value of a Real? Its values from when"
    .. " it stopped are replaced. Raw gold, spending and quantities don't change.",
  button1 = "Re-price",
  button2 = "Cancel",
  OnAccept = function(_, key)
    reprice(key)
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

-- Fills a list row from a history row. The ScrollBox recycles row frames,
-- so a frame gets its cells, click handler and tooltip the first time it
-- is used. The cells sit in a band along the row's top, the note under
-- them.
local function initListRow(row, entry)
  if not row.cells then
    row.band = CreateFrame("Frame", nil, row)
    row.band:SetPoint("TOPLEFT")
    row.band:SetPoint("TOPRIGHT")
    row.band:SetHeight(ROW_HEIGHT)
    row.cells = cells(row.band, LIST_COLUMNS, "GameFontHighlightSmall")
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.note:SetPoint("TOPLEFT", row.band, "BOTTOMLEFT", NOTE_X, 0)
    row.note:SetPoint("TOPRIGHT", row.band, "BOTTOMRIGHT")
    row.note:SetJustifyH("LEFT")
    row.note:SetWordWrap(false)
    ns.addRowHighlight(row)
    row:SetScript("OnClick", function(self)
      local detail, reason = ns.tracker:sessionDetail(self.entry.key)
      if detail then
        ns.clearTrail()
        backSection = nil
        showDetail(detail)
      else
        ns.print(reason)
        rebuildList()
      end
    end)
    row:SetScript("OnEnter", function(self)
      local shown = self.entry
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ns.startZoneText(shown.startZone))
      GameTooltip:AddLine(("%s, started %s"):format(
        ns.characterText(shown.character), ns.timestampText(shown.startedAt)), 1, 1, 1)
      if shown.note then
        GameTooltip:AddLine(shown.note, 1, 1, 1, true)
      end
      GameTooltip:AddLine("Click for the session's detail.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
  end
  row.entry = entry
  for index, column in ipairs(LIST_COLUMNS) do
    row.cells[index]:SetText(column.text(entry))
  end
  row.note:SetText(entry.note or "")
  row.note:SetShown(entry.note ~= nil)
end

local function rowHeight(entry)
  return entry.note and NOTE_ROW_HEIGHT or ROW_HEIGHT
end

local function buildList()
  listView = CreateFrame("Frame", nil, pane)
  listView:SetAllPoints()
  for index, entry in ipairs(SCOPES) do
    local button = ns.choiceButton(listView, entry.label, SCOPE_BUTTON_WIDTH, BUTTON_HEIGHT, function()
      scope = entry.id
      rebuildList(true)
    end)
    button:SetPoint("TOPLEFT", (index - 1) * (SCOPE_BUTTON_WIDTH + SECTION_GAP / 2), 0)
    scopeButtons[entry.id] = button
  end

  filterBox = CreateFrame("EditBox", nil, listView, "SearchBoxTemplate")
  filterBox:SetSize(FILTER_WIDTH, FILTER_HEIGHT)
  filterBox:SetPoint("TOPRIGHT", -2, -(BUTTON_HEIGHT - FILTER_HEIGHT) / 2)
  filterBox:SetMaxLetters(ns.SessionNote.MAX_CHARACTERS)
  filterBox.Instructions:SetText("Zone, character or note")
  -- The template shows its instructions and clear button as the text
  -- changes; the list follows.
  filterBox:HookScript("OnTextChanged", function()
    if listScrollBox then
      rebuildList(true)
    end
  end)

  local y = -BUTTON_HEIGHT - SECTION_GAP
  headings(listView, LIST_COLUMNS, y)
  listScrollBox = scrollList(listView, y - HEADING_HEIGHT, initListRow, rowHeight)
  noSessions = emptyText(listView, "")
  noSessions:SetPoint("TOPLEFT", 0, y - HEADING_HEIGHT - 4)
end

local function buildDetail()
  detailView = CreateFrame("Frame", nil, pane)
  detailView:SetAllPoints()
  detailView:Hide()

  -- The header holds the detail's buttons: Back on the left, Copy,
  -- Re-price and Delete on the right.
  local detailHeader = CreateFrame("Frame", nil, detailView)
  detailHeader:SetPoint("TOPLEFT")
  detailHeader:SetPoint("TOPRIGHT")
  detailHeader:SetHeight(BUTTON_HEIGHT)

  local function headerButton(text, onClick)
    local button = CreateFrame("Button", nil, detailHeader, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
  end

  local back = headerButton("Back", goBack)
  back:SetPoint("LEFT")

  local title = detailHeader:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", back, "RIGHT", SECTION_GAP, 0)
  title:SetText("Session detail")

  local delete = headerButton("Delete", function()
    StaticPopup_Show("KEZAN_DELETE_SESSION", ns.characterText(shownDetail.character),
      ns.timestampText(shownDetail.startedAt), shownDetail.key)
  end)
  delete:SetPoint("RIGHT")

  local repriceButton = headerButton("Re-price", function()
    StaticPopup_Show("KEZAN_REPRICE_SESSION", nil, nil, shownDetail.key)
  end)
  repriceButton:SetPoint("RIGHT", delete, "LEFT", -SECTION_GAP, 0)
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

  local copy = headerButton("Copy", function()
    sessionDetail:copy()
  end)
  copy:SetPoint("RIGHT", repriceButton, "LEFT", -SECTION_GAP, 0)

  -- Hiding the view, or the window or pane around it, drops the Delete and
  -- Re-price questions, so that neither is still up when the detail is
  -- next shown.
  detailView:SetScript("OnHide", function()
    StaticPopup_Hide("KEZAN_DELETE_SESSION")
    StaticPopup_Hide("KEZAN_REPRICE_SESSION")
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
