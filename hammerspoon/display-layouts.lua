-- Profiles stay in Hammerspoon's local settings, including private window titles.
local M = {}
local moduleDir = debug.getinfo(1, "S").source:sub(2):match("^(.*)/")
local desktops = dofile(moduleDir .. "/desktops.lua")
local settingsKey = "displayLayouts.v1"
local profiles = hs.settings.get(settingsKey) or {}
M.windows = hs.window.filter.new():setDefaultFilter({})

local function signature(screens)
  local ids = hs.fnutils.imap(screens, function(s) return s.uuid end)
  table.sort(ids)
  return table.concat(ids, ":")
end

local function screens()
  return hs.fnutils.imap(hs.screen.allScreens(), function(s)
    return { uuid = s:getUUID(), name = s:name(), frame = s:fullFrame().table }
  end)
end

function M.signature()
  return signature(screens())
end

function M.topology()
  local frames = hs.fnutils.imap(screens(), function(screen)
    local f = screen.frame
    return table.concat({ screen.uuid, f.x, f.y, f.w, f.h }, ":")
  end)
  table.sort(frames)
  return table.concat(frames, "|")
end

function M.hasProfile()
  return profiles[M.signature()] ~= nil
end

local function notify(message)
  print("Display layouts: " .. message)
  hs.alert.show(message)
end

local function standardApp(window)
  if not window:id() or not window:isStandard() or window:isFullScreen() then return nil end
  return window:application()
end

local function onlyUserSpace(spaces)
  if #spaces == 1 and hs.spaces.spaceType(spaces[1]) == "user" then return spaces[1] end
end

local function userSpace(window)
  return onlyUserSpace(hs.spaces.windowSpaces(window) or {})
end

function M.save(name)
  if not hs.spaces.screensHaveSeparateSpaces() then
    notify("Enable Displays have separate Spaces before saving a layout")
    return false
  end
  local snapshot = { name = name or "Saved layout", screens = screens(), spaces = {},
    activeSpaces = hs.spaces.activeSpaces(), windows = {} }
  for _, screen in ipairs(snapshot.screens) do
    snapshot.spaces[screen.uuid] = desktops.list(screen.uuid)
  end
  for _, window in ipairs(M.windows:getWindows()) do
    local app = standardApp(window)
    local bundle = app and app:bundleID()
    local space = bundle and userSpace(window)
    if space then
      local screen = hs.fnutils.find(snapshot.screens, function(s)
        return hs.fnutils.contains(snapshot.spaces[s.uuid], space)
      end)
      if screen then
        table.insert(snapshot.windows, { id = window:id(), pid = app:pid(),
          bundle = bundle, title = window:title(), screen = screen.uuid,
          frame = window:frame().table, spaces = { space } })
      end
    end
  end
  if #snapshot.windows == 0 then
    notify("No windows available to save; check Accessibility access")
    return false
  end
  profiles[signature(snapshot.screens)] = snapshot
  hs.settings.set(settingsKey, profiles)
  notify("Saved " .. snapshot.name .. ": " .. #snapshot.windows .. " windows")
  return true
end

local function uniqueBy(items, key)
  local index = {}
  for _, item in ipairs(items) do
    local k = key(item)
    if k then
      if index[k] == nil then index[k] = item else index[k] = false end
    end
  end
  return index
end

-- Reserve exact matches first. A changed title can fall back to the app only
-- when that app had one saved window and has one unmatched current window.
local function matchWindows(saved)
  local available = {}
  for _, window in ipairs(M.windows:getWindows()) do
    local app = standardApp(window)
    local bundle = app and app:bundleID()
    if bundle and userSpace(window) then
      available[#available + 1] = { window = window, bundle = bundle,
        id = window:id(), pid = app:pid(), title = window:title() }
    end
  end
  local app = function(item) return item.bundle end
  local savedApps = uniqueBy(saved, app)
  local keys = {
    function(item)
      return item.bundle and table.concat({ item.bundle, item.pid, item.id }, ":")
    end,
    function(item)
      return item.bundle and item.title and item.title ~= "" and (item.bundle .. ":" .. item.title)
    end,
    function(item) return savedApps[item.bundle] and item.bundle end,
  }
  local result, used = {}, {}
  local remaining = saved
  for _, key in ipairs(keys) do
    local savedIndex = uniqueBy(remaining, key)
    local openIndex = uniqueBy(hs.fnutils.filter(available, function(item)
      return not used[item.id]
    end), key)
    for k, item in pairs(savedIndex) do
      local match = openIndex[k]
      if item and match then
        result[item], used[match.id] = match.window, true
      end
    end
    remaining = hs.fnutils.filter(remaining, function(item) return not result[item] end)
  end
  return result
end

-- macOS can give a desktop a new ID or hand it to another display after a reconnect,
-- so a saved ID that is gone falls back to its old slot if it is unclaimed.
local function mapDesktops(saved, current)
  local targets, used = {}, {}
  for _, id in ipairs(saved) do
    if hs.fnutils.contains(current, id) then targets[id], used[id] = id, true end
  end
  for i, id in ipairs(saved) do
    local target = current[i]
    if not targets[id] and target and not used[target] then
      targets[id], used[target] = target, true
    end
  end
  return targets
end

local function targetsFor(profile)
  local targets = {}
  for uuid, saved in pairs(profile.spaces) do
    targets[uuid] = mapDesktops(saved, desktops.list(uuid))
  end
  return targets
end

local function windowTarget(targets, item)
  return (targets[item.screen] or {})[item.spaces[1]]
end

local function translate(frame, oldScreen, newScreen)
  return { x = newScreen.x + frame.x - oldScreen.x, y = newScreen.y + frame.y - oldScreen.y,
    w = frame.w, h = frame.h }
end

local function atFrame(window, target)
  local current = window:frame()
  return current and math.abs(current.x - target.x) <= 1 and math.abs(current.y - target.y) <= 1
    and math.abs(current.w - target.w) <= 1 and math.abs(current.h - target.h) <= 1
end

local function append(list, more)
  table.move(more, 1, #more, #list + 1, list)
  return list
end

local function restore()
  local profile = profiles[M.signature()]
  if not profile then return nil, "No saved layout for these monitors" end
  if not hs.spaces.screensHaveSeparateSpaces() then
    return nil, "Enable Displays have separate Spaces before restoring"
  end

  local wanted = {}
  for uuid, saved in pairs(profile.spaces) do wanted[uuid] = #saved end
  local failures = desktops.ensureCount(wanted)

  local targets = targetsFor(profile)
  local matches = matchWindows(profile.windows)
  local placed, assignments, postconditions = {}, {}, {}
  for _, item in ipairs(profile.windows) do
    local window = matches[item]
    if window then
      local old = hs.fnutils.find(profile.screens, function(s) return s.uuid == item.screen end)
      local screen = hs.screen.find(item.screen)
      if old and screen then
        placed[#placed + 1] = { window = window, frame = translate(item.frame, old.frame, screen:fullFrame()) }
      end
      local space = windowTarget(targets, item)
      if space then
        assignments[#assignments + 1] = { window = window, space = space }
      else
        failures[#failures + 1] = item.bundle .. ": saved desktop has no match on this display"
      end
    end
  end
  append(failures, desktops.assign(assignments))

  local active = {}
  for uuid, savedID in pairs(profile.activeSpaces) do
    -- Full-screen Spaces were never saved as user desktops.
    if hs.fnutils.contains(profile.spaces[uuid] or {}, savedID) then
      active[uuid] = targets[uuid][savedID]
      if not active[uuid] then
        failures[#failures + 1] = "Display " .. uuid .. ": saved active desktop has no match"
      end
    end
  end
  append(failures, desktops.activate(active))

  -- WindowServer can reposition a window when sending it to another display.
  for _, p in ipairs(placed) do
    if not atFrame(p.window, p.frame) then p.window:setFrame(p.frame, 0) end
    postconditions[#postconditions + 1] = { problem = "Window " .. p.window:id() .. ": saved frame did not stick",
      holds = function() return atFrame(p.window, p.frame) end }
  end
  for _, a in ipairs(assignments) do
    postconditions[#postconditions + 1] = { problem = "Window " .. a.window:id() .. ": desktop assignment did not stick",
      holds = function() return userSpace(a.window) == a.space end }
  end
  for uuid, space in pairs(active) do
    postconditions[#postconditions + 1] = { problem = "Display " .. uuid .. ": active desktop did not change",
      holds = function() return hs.spaces.activeSpaceOnScreen(uuid) == space end }
  end
  return { restored = #placed, saved = #profile.windows, failures = failures, name = profile.name }, postconditions
end

function M.restore(quiet)
  local ok, result, postconditions = pcall(restore)
  if not ok then postconditions, result = result, nil end
  if not result then
    if not quiet then notify(tostring(postconditions)) end
    print("Display layouts: " .. tostring(postconditions))
    return nil, postconditions
  end
  local setup = M.topology()
  if M.verifyTimer then M.verifyTimer:stop() end
  M.verifyTimer = hs.timer.doAfter(1, function()
    if M.topology() ~= setup then return end
    local unmet = hs.fnutils.filter(postconditions, function(check) return not check.holds() end)
    append(result.failures, hs.fnutils.imap(unmet, function(check) return check.problem end))
    result.verified = true
    M.lastResult = result
    notify("Positioned " .. result.name .. ": " .. result.restored .. "/" .. result.saved .. " windows"
      .. (#result.failures > 0 and "; layout incomplete (see Console)" or ""))
    for _, failure in ipairs(result.failures) do print("Display layouts: " .. failure) end
  end)
  return result
end

M.menu = hs.menubar.new():setTitle("Layouts"):setMenu(function()
  local current = profiles[M.signature()]
  return {
    { title = current and ("Current profile: " .. current.name) or "No saved profile for these monitors", disabled = true },
    { title = "Restore saved layout", disabled = not current, fn = function() M.restore() end },
    { title = "Save current layout…", fn = function()
      local button, name = hs.dialog.textPrompt("Save display layout",
        "Save windows and desktops for the connected monitors.", current and current.name or "Home", "Save", "Cancel")
      if button == "Save" and name ~= "" then M.save(name) end
    end },
  }
end)

return M
