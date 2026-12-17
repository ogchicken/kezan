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

local function luaFiles(directory, prefix)
  local files = {}
  for name in lfs.dir(directory) do
    -- Files only: CI installs Lua into a .lua directory in the root.
    if name:match("^[^%.].*%.lua$") and lfs.attributes(directory .. "/" .. name, "mode") == "file" then
      table.insert(files, prefix .. name)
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
  local rootFiles = luaFiles(".", "")
  local coreFiles = luaFiles("Core", "Core\\")

  it("are each listed in Kezan.toc, and the TOC lists no file that is missing", function()
    local toc = readFile("Kezan.toc")
    local listed = {}
    for line in toc:gmatch("[^\r\n]+") do
      if not line:match("^#") and line:match("%S") then
        listed[line:match("^%s*(.-)%s*$")] = true
      end
    end
    local present = {}
    for _, path in ipairs(rootFiles) do
      present[path] = true
    end
    for _, path in ipairs(coreFiles) do
      present[path] = true
    end
    for path in pairs(present) do
      assert.is_true(listed[path] == true, path .. " is not in Kezan.toc")
    end
    for path in pairs(listed) do
      assert.is_true(present[path] == true, path .. " is in Kezan.toc but missing")
    end
  end)

  it("register every section, block, tab, column and command in its order list", function()
    local mainWindow = readFile("MainWindow.lua")
    local sessionDetail = readFile("SessionDetail.lua")
    local dropTable = readFile("DropTable.lua")
    local kezan = readFile("Kezan.lua")

    assertListed(registeredEverywhere(rootFiles, "ns.addMainWindowSection"),
      orderList(mainWindow, "SECTION_ORDER"), "SECTION_ORDER")
    assertListed(registeredEverywhere(rootFiles, "ns.addSessionDetailBlock"),
      orderList(sessionDetail, "BLOCK_ORDER"), "SessionDetail.lua's BLOCK_ORDER")
    assertListed(registeredEverywhere(rootFiles, "ns.addSessionDetailTab"),
      orderList(sessionDetail, "TAB_ORDER"), "TAB_ORDER")
    assertListed(registeredEverywhere(rootFiles, "ns.addDropDetailBlock"),
      orderList(dropTable, "BLOCK_ORDER"), "DropTable.lua's BLOCK_ORDER")
    assertListed(registeredEverywhere(rootFiles, "ns.addDropDetailColumn"),
      orderList(dropTable, "COLUMN_ORDER"), "COLUMN_ORDER")
    assertListed(registeredEverywhere(rootFiles, "ns.addCommand", "sessionCommand"),
      orderList(kezan, "HELP_ORDER"), "HELP_ORDER")
  end)
end)
