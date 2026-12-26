local lfs = require("lfs")

-- Static checks of the in-game layer, which busted cannot run: the TOC
-- loads every addon file, and every section, block, tab, column and
-- command a file registers is in its order list (CODING_STANDARDS.md,
-- "Orders are explicit, never the TOC's"). A missing entry raises no
-- error in game; it only falls to the end of its list.

local function readFile(path)
  local file = assert(io.open(path, "rb"))
  local text = file:read("*a")
  file:close()
  return text
end

-- The folders that hold no addon file: the specs, and where the rocks
-- install. Names that start with a period are skipped too: CI installs Lua
-- into a .lua directory in the root.
local NOT_ADDON = { spec = true, lua_modules = true }

-- Every .lua file under `directory`, in every folder below it, as a path
-- from the root with forward slashes, sorted.
local function luaFiles(directory, files)
  files = files or {}
  for name in lfs.dir(directory) do
    local path = directory == "." and name or directory .. "/" .. name
    local mode = not name:match("^%.") and lfs.attributes(path, "mode")
    if mode == "file" and name:match("%.lua$") then
      table.insert(files, path)
    elseif mode == "directory" and not (directory == "." and NOT_ADDON[name]) then
      luaFiles(path, files)
    end
  end
  table.sort(files)
  return files
end

-- The quoted strings of the table assigned to `name` in `text`, in order.
local function orderList(text, name)
  local body = text:match("local " .. name .. "%s*=%s*(%b{})")
  assert(body, name .. " not found")
  local list = {}
  for id in body:gmatch('"([^"]+)"') do
    table.insert(list, id)
  end
  return list
end

-- The ids registered by calls to `call` in `text`: its first string
-- argument, or the `id = "…"` of the table it is given. A call that
-- passes a variable on, as a wrapper does, is skipped: the wrapper's own
-- calls are read instead, and an id in the order list that nothing
-- registers still fails.
local function registered(text, call)
  local ids = {}
  local pattern = call:gsub("%.", "%%.") .. "%("
  local position = 1
  while true do
    local start, finish = text:find(pattern, position)
    if not start then
      break
    end
    local lineStart = text:sub(1, start):match(".*\n()") or 1
    local isComment = text:sub(lineStart, start):match("^%s*%-%-")
    local isDefinition = text:sub(math.max(1, start - 9), start - 1) == "function "
    if not isComment and not isDefinition then
      local rest = text:sub(finish + 1, finish + 300)
      local id = rest:match('^%s*"([^"]+)"') or rest:match('^%s*{%s*id%s*=%s*"([^"]+)"')
      if not id then
        assert(rest:match("^%s*[%a_][%w_]*%s*[,)]"),
          ("a call to %s whose id can't be read: %s"):format(call, rest:sub(1, 60)))
      end
      table.insert(ids, id)
    end
    position = finish + 1
  end
  return ids
end

local function registeredEverywhere(files, ...)
  local ids = {}
  for _, path in ipairs(files) do
    local text = readFile(path)
    for _, call in ipairs({ ... }) do
      for _, id in ipairs(registered(text, call)) do
        table.insert(ids, id)
      end
    end
  end
  return ids
end

local function asSet(list)
  local set = {}
  for _, id in ipairs(list) do
    set[id] = true
  end
  return set
end

local function assertListed(ids, list, listName)
  local listed = asSet(list)
  assert.is_true(#ids > 0, "nothing registered for " .. listName)
  for _, id in ipairs(ids) do
    assert.is_true(listed[id] == true, ("%q is registered but not in %s"):format(id, listName))
  end
  local seen = asSet(ids)
  for _, id in ipairs(list) do
    assert.is_true(seen[id] == true, ("%q is in %s but nothing registers it"):format(id, listName))
  end
end

describe("the addon's files", function()
  -- A tooltip filled by another file would pass for a link in chat, and be
  -- given advice as if nobody had the item (UI/Tooltip.lua).
  it("show an item's tooltip through ns.showItemTooltip alone", function()
    for _, path in ipairs(luaFiles(".")) do
      if path ~= "UI/Tooltip.lua" then
        local text = readFile(path)
        for _, call in ipairs({ "SetHyperlink", "SetItemByID", "SetBagItem", "SetInventoryItem", "SetItemKey" }) do
          assert.is_nil(text:find("[:.]" .. call .. "%("), path .. " calls " .. call)
        end
      end
    end
  end)

  local addonFiles = luaFiles(".")
  -- The in-game layer: every addon file outside the session core.
  local inGameFiles = {}
  for _, path in ipairs(addonFiles) do
    if not path:match("^Core/") then
      table.insert(inGameFiles, path)
    end
  end

  it("are each listed in Kezan.toc, and the TOC lists no file that is missing", function()
    local toc = readFile("Kezan.toc")
    local listed = {}
    for line in toc:gmatch("[^\r\n]+") do
      if not line:match("^#") and line:match("%S") then
        listed[line:match("^%s*(.-)%s*$")] = true
      end
    end
    -- The TOC writes paths with backslashes.
    local present = {}
    for _, path in ipairs(addonFiles) do
      present[(path:gsub("/", "\\"))] = true
    end
    for path in pairs(present) do
      assert.is_true(listed[path] == true, path .. " is not in Kezan.toc")
    end
    for path in pairs(listed) do
      assert.is_true(present[path] == true, path .. " is in Kezan.toc but missing")
    end
  end)

  it("register every section, block, tab, column and command in its order list", function()
    local mainWindow = readFile("UI/MainWindow.lua")
    local sessionDetail = readFile("UI/SessionDetail.lua")
    local dropTable = readFile("UI/DropTable.lua")
    local kezan = readFile("Kezan.lua")

    assertListed(registeredEverywhere(inGameFiles, "ns.addMainWindowSection"),
      orderList(mainWindow, "SECTION_ORDER"), "SECTION_ORDER")
    assertListed(registeredEverywhere(inGameFiles, "ns.addSessionDetailBlock"),
      orderList(sessionDetail, "BLOCK_ORDER"), "UI/SessionDetail.lua's BLOCK_ORDER")
    assertListed(registeredEverywhere(inGameFiles, "ns.addSessionDetailTab"),
      orderList(sessionDetail, "TAB_ORDER"), "TAB_ORDER")
    assertListed(registeredEverywhere(inGameFiles, "ns.addDropDetailBlock"),
      orderList(dropTable, "BLOCK_ORDER"), "UI/DropTable.lua's BLOCK_ORDER")
    assertListed(registeredEverywhere(inGameFiles, "ns.addDropDetailColumn"),
      orderList(dropTable, "COLUMN_ORDER"), "COLUMN_ORDER")
    assertListed(registeredEverywhere(inGameFiles, "ns.addCommand", "sessionCommand"),
      orderList(kezan, "HELP_ORDER"), "HELP_ORDER")
  end)

  -- Game/Changes.lua tells the pages on screen by hooking these calls: one
  -- left out would leave them showing the values from before.
  it("hear of every call of the tracker's that values items again", function()
    local tracker, setters = readFile("Core/Tracker.lua"), {}
    for name, body in tracker:gmatch("\nfunction Tracker:(%w+)(.-)\nend\n") do
      if body:find("self:refresh()", 1, true) then
        table.insert(setters, name)
      end
    end
    assertListed(setters, orderList(readFile("Game/Changes.lua"), "VALUE_SETTERS"), "VALUE_SETTERS")
  end)

  -- What the running session counts: a call left out would leave a page
  -- showing the figures from before it.
  it("hear of every call of the tracker's that counts something", function()
    local tracker, listed = readFile("Core/Tracker.lua"), {}
    for _, name in ipairs(orderList(readFile("Game/Changes.lua"), "FARM_CALLS")) do
      assert.is_truthy(tracker:find("\nfunction Tracker:" .. name .. "(", 1, true), name)
      listed[name] = true
    end
    -- Told where they are called, or changing nothing the pages show.
    local excepted = {
      chatLine = "Game/Chat.lua tells the player's own lines",
      otherMoney = "in no figure: the Session section redraws by itself",
      bought = "the purchase's spending is told",
      unreadableLine = "the Session section and the frame alone show it",
      encounterStarted = "a pull is counted when it ends",
      readCurrencies = "it tells the Reals it finds through realsCounted",
      moneyOwner = "it only reads",
      now = "it reads the clock, and moves no figure",
      moneyReceived = "Game/DungeonRuns.lua tells the coin it counted",
      gameLoaded = "the clock of a session found at login, before any page is open",
    }
    -- A call that asks for the session running, or the one spending goes to,
    -- counts something of it.
    for name, body in tracker:gmatch("\nfunction Tracker:(%w+)(.-)\nend\n") do
      if (body:find("self:runningSession()", 1, true) or body:find("self:spendingSession()", 1, true))
        and not excepted[name] then
        assert.is_true(listed[name], name)
      end
    end
  end)

  -- And which session is where: one swapped past these calls would leave
  -- the pages naming another.
  it("hear of every session that starts, stops or is set aside", function()
    local tracker, listed = readFile("Core/Tracker.lua"), {}
    for _, name in ipairs(orderList(readFile("Game/Changes.lua"), "SESSION_CALLS")) do
      assert.is_truthy(tracker:find("\nfunction Tracker:" .. name .. "(", 1, true), name)
      listed[name] = true
    end
    local writers = {}
    for name, body in tracker:gmatch("\nfunction Tracker:(%w+)(.-)\nend\n") do
      if body:find("currentSessions%[[^\n]-%] = ") or body:find("setAside%[[^\n]-%] = ")
        or body:find("remove(self.saved.history", 1, true) then
        table.insert(writers, name)
        assert.is_true(listed[name], name)
      end
    end
    table.sort(writers)
    assert.are.same({ "deleteSession", "setCurrentSession", "setSessionAside" }, writers)
  end)
end)
