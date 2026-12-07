local fnutils = {
  filter = function(t, f) local o = {} for _, v in ipairs(t) do if f(v) then o[#o + 1] = v end end return o end,
  imap = function(t, f) local o = {} for i, v in ipairs(t) do o[i] = f(v) end return o end,
  find = function(t, f) for _, v in ipairs(t) do if f(v) then return v end end end,
  contains = function(t, x) for _, v in ipairs(t) do if v == x then return true end end return false end,
}

local function sameFrame(a, b)
  return a ~= nil and a.x == b.x and a.y == b.y and a.w == b.w and a.h == b.h
end

local function fakeWindow(id, bundle, title)
  local window = { frames = {}, bundle = bundle }
  function window.id() return id end
  function window.title() return title or bundle .. id end
  function window.isStandard() return true end
  function window.isFullScreen() return false end
  function window.application()
    return { pid = function() return 1 end, bundleID = function() return bundle end }
  end
  function window.setFrame(_, frame) window.frames[#window.frames + 1] = frame end
  function window.frame() return window.frames[#window.frames] end
  return window
end

local profile = { name = "Home", screens = {
    { uuid = "A", frame = { x = 0, y = 0, w = 100, h = 100 } },
    { uuid = "B", frame = { x = 100, y = 0, w = 100, h = 100 } } },
  spaces = { A = { 1, 679, 3 }, B = { 10 } }, activeSpaces = { A = 679, B = 10 },
  windows = {
    { id = 1, pid = 1, bundle = "editor", title = "editor1", screen = "A", spaces = { 679 },
      frame = { x = 10, y = 10, w = 50, h = 50 } },
    { id = 2, pid = 1, bundle = "chat", title = "chat2", screen = "A", spaces = { 3 },
      frame = { x = 20, y = 20, w = 50, h = 50 } },
    { id = 3, pid = 1, bundle = "mail", title = "mail3", screen = "B", spaces = { 10 },
      frame = { x = 120, y = 0, w = 50, h = 50 } } } }
local screenFrames = { A = { x = 0, y = 0, w = 100, h = 100 }, B = { x = 200, y = 0, w = 100, h = 100 } }
local windows = { fakeWindow(1, "editor"), fakeWindow(2, "chat"), fakeWindow(3, "mail") }
local windowSpaces = { [1] = { 1 }, [2] = { 1 }, [3] = { 10 } }
local shownAfterRestore = { A = 1, B = 10 }
local currentDesktops = { A = { 1, 2 }, B = { 10 } }

local calls, brokenCalls, verify, place, subscribers = {}, {}, nil, nil, nil
local desktops = {
  list = function(uuid) return currentDesktops[uuid] end,
  ensureCount = function(wanted) calls.wanted = wanted return { "Cannot create desktops" } end,
  assign = function(assignments) calls.assignments = assignments return {} end,
  activate = function(active) calls.active = active return {} end,
}
local function broken(name)
  return function() brokenCalls[#brokenCalls + 1] = name return true end
end

local hs = {
  fnutils = fnutils,
  settings = { get = function() return { ["A:B"] = profile } end, set = function() end },
  window = { filter = {
    windowCreated = "created",
    windowDestroyed = "destroyed",
    new = function()
      return {
        setDefaultFilter = function(self) return self end,
        getWindows = function() return windows end,
        subscribe = function(_, callbacks) subscribers = callbacks end,
      }
    end,
  } },
  screen = {
    allScreens = function()
      return fnutils.imap({ "A", "B" }, function(uuid)
        return { getUUID = function() return uuid end, name = function() return uuid end,
          fullFrame = function() return { table = screenFrames[uuid] } end }
      end)
    end,
    find = function(uuid) return { fullFrame = function() return screenFrames[uuid] end } end,
  },
  spaces = {
    screensHaveSeparateSpaces = function() return true end,
    windowSpaces = function(window) return windowSpaces[window:id()] or {} end,
    spaceType = function() return "user" end,
    allSpaces = function() return currentDesktops end,
    windowsForSpace = function(space) return space == 10 and { 98 } or {} end,
    activeSpaceOnScreen = function(uuid) return shownAfterRestore[uuid] end,
    moveWindowToSpace = broken("moveWindowToSpace"),
    gotoSpace = broken("gotoSpace"),
    addSpaceToScreen = broken("addSpaceToScreen"),
  },
  timer = {
    doAfter = function(_, fn) verify = fn return { stop = function() end } end,
    delayed = { new = function(_, fn)
      return {
        start = function() place = fn end,
        stop = function() place = nil end,
      }
    end },
  },
  caffeinate = { sessionProperties = function() return {} end },
  alert = { show = function() end },
  menubar = { new = function()
    local menu = {}
    function menu.setTitle() return menu end
    function menu.setMenu() return menu end
    return menu
  end },
}

local env = setmetatable({ hs = hs, print = function() end, dofile = function(path)
  assert(path:match("/desktops%.lua$"), "display-layouts.lua must load desktops.lua from its own folder")
  return desktops
end }, { __index = _G })
local layouts = assert(loadfile("hammerspoon/display-layouts.lua", "t", env))()
local result = layouts.restore(true)

assert(#brokenCalls == 0,
  "Restore must not call hs.spaces desktop writes, which do nothing or fail on macOS 27: "
  .. table.concat(brokenCalls, ", "))
assert(calls.wanted and calls.wanted.A == 3 and calls.wanted.B == 1,
  "Restore must ask for as many desktops on each display as the profile saved")
assert(result and result.restored == 3
  and sameFrame(windows[1].frames[1], { x = 10, y = 10, w = 50, h = 50 })
  and sameFrame(windows[2].frames[1], { x = 20, y = 20, w = 50, h = 50 })
  and sameFrame(windows[3].frames[1], { x = 220, y = 0, w = 50, h = 50 }),
  "A failed desktop creation must not stop windows from returning to their saved frames on their saved displays")
assert(#calls.assignments == 2
  and calls.assignments[1].window == windows[1] and calls.assignments[1].space == 2
  and calls.assignments[2].window == windows[3] and calls.assignments[2].space == 10,
  "Drifted desktop IDs must map by position, and a window whose desktop has no match must not be moved")
assert(calls.active.A == 2 and calls.active.B == 10,
  "Each display must switch to its saved active desktop through the mapped ID")
assert(#result.failures == 2,
  "Restore must report both the failed creation and the window it could not put on a desktop")

verify()
local reported = table.concat(result.failures, "\n")
assert(result.verified and #result.failures == 4
  and reported:find("Window 1:", 1, true) and reported:find("Display A:", 1, true),
  "The check after restore must report the window and the display that missed their desktops, and nothing else")

-- The old position now belongs to a surviving desktop. Do not put the editor
-- on a random unused desktop or the old ID that migrated to display B.
currentDesktops = { A = { 1, 3, 2 }, B = { 10, 679 } }
local drifted = layouts.restore(true)
assert(#calls.assignments == 2 and calls.assignments[1].window == windows[2]
  and calls.assignments[1].space == 3 and not calls.active.A,
  "A conflicting desktop slot must be skipped while surviving desktop IDs keep their assignments")
assert(table.concat(drifted.failures, "\n"):find("saved active desktop has no match", 1, true))

local duplicate = { id = 20, pid = 2, bundle = "editor", title = "editor1", screen = "B",
  spaces = { 10 }, frame = profile.windows[3].frame }
profile.windows[#profile.windows + 1] = duplicate
local exact, reopened = windows[1], fakeWindow(21, "editor", "editor1")
windows[1], windowSpaces[21] = reopened, { 1 }
assert(layouts.restore(true).restored == 2, "One title cannot identify two saved windows")
windows[4] = exact
assert(layouts.restore(true).restored == 4, "An exact match must be reserved before matching titles")
windows[1], windows[4] = exact, nil
profile.windows[#profile.windows] = nil

-- Put a replacement in the editor's old slot and verify that new windows
-- use the same desktop resolution as full restore, without switching Spaces.
currentDesktops.A = { 1, 2, 3 }
calls.assignments, calls.active = {}, nil
desktops.assign = function(assignments)
  calls.assignments = assignments
  for _, a in ipairs(assignments) do windowSpaces[a.window:id()] = { a.space } end
  return {}
end
layouts.startPlacement()
subscribers.created(exact)
subscribers.created(fakeWindow(98, "editor"))
assert(not place, "Windows open before the watcher started must stay where they are")

local newEditor = fakeWindow(99, "editor", "Different title")
windowSpaces[99], windowSpaces[100], windowSpaces[101] = { 10 }, { 10 }, { 1, 10 }
subscribers.created(newEditor)
subscribers.created(fakeWindow(100, "unlisted"))
subscribers.created(fakeWindow(101, "editor", "Sticky window"))
layouts.pausePlacement()
assert(not place, "A pending window must wait while the displays settle")
layouts.resumePlacement()
place()
assert(#calls.assignments == 1 and calls.assignments[1].window == newEditor
  and windowSpaces[99][1] == 2 and not calls.active,
  "Only new windows with a saved destination move, and the visible desktop stays put")

profile.windows[#profile.windows + 1] = duplicate
local namedEditor, unknownEditor = fakeWindow(102, "editor", "editor1"), fakeWindow(103, "editor", "Untitled")
windowSpaces[102], windowSpaces[103] = { 3 }, { 3 }
subscribers.created(namedEditor)
subscribers.created(unknownEditor)
place()
assert(#calls.assignments == 0,
  "A new window cannot choose between saved desktops with duplicate titles or no matching title")
duplicate.title = "Second project"
local secondEditor = fakeWindow(104, "editor", "Second project")
windowSpaces[104] = { 3 }
subscribers.created(secondEditor)
place()
assert(#calls.assignments == 1 and windowSpaces[104][1] == 10,
  "A unique title can place a new window for an app with multiple desktops")
print("Display restore checks passed")
