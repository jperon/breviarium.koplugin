local path = os.getenv("BREVIARIUM_PROFIL")
local enabled = path ~= nil and path ~= ""
local file = nil
local t0 = nil
local clock = nil
local module_seen = nil
local max_rss = 0
local rows = 0
local profil = { }
local clockNow
clockNow = function()
  if not (clock) then
    clock = os.clock
    local ok, ffi = pcall(require, "ffi")
    if ok and ffi then
      local declared = pcall(ffi.cdef, [[typedef struct { long tv_sec; long tv_nsec; } breviarium_timespec;
int clock_gettime(int clockid, breviarium_timespec *tp);
]])
      if declared then
        local ts = ffi.new("breviarium_timespec")
        local usable = pcall(function()
          return ffi.C.clock_gettime(1, ts)
        end)
        if usable then
          clock = function()
            ffi.C.clock_gettime(1, ts)
            return tonumber(ts.tv_sec) + tonumber(ts.tv_nsec) / 1e9
          end
        end
      end
    end
  end
  return clock()
end
local rssKb
rssKb = function()
  local f = io.open("/proc/self/status", "r")
  if not (f) then
    return 0
  end
  local rss = 0
  for line in f:lines() do
    local n = line:match("^VmRSS:%s+(%d+) kB")
    if n then
      rss = tonumber(n)
      break
    end
  end
  f:close()
  return rss
end
local sanitize
sanitize = function(value)
  local s = value == nil and "" or tostring(value)
  s = s:gsub("[\t\r\n]+", " ")
  return s:sub(1, 4000)
end
local ensure
ensure = function()
  if file then
    return file
  end
  file = io.open(path, "w")
  if not (file) then
    enabled = false
    profil.enabled = false
    return nil
  end
  t0 = clockNow()
  file:write("# t\tstage\tname\tdur_ms\tlua_kb\trss_kb\tdetail\n")
  return file
end
local writeRow
writeRow = function(stage, name, duration, detail)
  if not (enabled) then
    return 
  end
  local f = ensure()
  if not (f) then
    return 
  end
  local t = clockNow() - t0
  local lua_kb = collectgarbage("count")
  local rss = rssKb()
  if rss > max_rss then
    max_rss = rss
  end
  rows = rows + 1
  f:write(string.format("%.3f\t%s\t%s\t%.1f\t%d\t%d\t%s\n", t, stage, name, duration * 1000, lua_kb, rss, sanitize(detail)))
  return f:flush()
end
local snapshot
snapshot = function()
  local set = { }
  for name in pairs(package.loaded) do
    set[name] = true
  end
  return set
end
local start
start = function(stage, name)
  if not (enabled) then
    return nil
  end
  module_seen = module_seen or snapshot()
  clockNow()
  return {
    stage = stage,
    name = name,
    t = clockNow()
  }
end
local stop
stop = function(handle, detail)
  if not (handle and enabled) then
    return 
  end
  return writeRow(handle.stage, handle.name, clockNow() - handle.t, detail)
end
local event
event = function(stage, name, detail)
  if not (enabled) then
    return 
  end
  module_seen = module_seen or snapshot()
  return writeRow(stage, name, 0, detail)
end
local newModules
newModules = function()
  if not (enabled) then
    return ""
  end
  if not (module_seen) then
    return ""
  end
  local names = { }
  for name in pairs(package.loaded) do
    if not (module_seen[name]) then
      names[#names + 1] = name
    end
  end
  module_seen = snapshot()
  table.sort(names)
  return table.concat(names, ",")
end
local finish
finish = function()
  if not (file) then
    return 
  end
  file:flush()
  file:close()
  file = nil
end
local setPath
setPath = function(value)
  if rows > 0 then
    return false
  end
  path = value
  enabled = value ~= nil and value ~= ""
  profil.enabled = enabled
  file = nil
  return true
end
profil.enabled = enabled
profil.start = start
profil.stop = stop
profil.event = event
profil.newModules = newModules
profil.finish = finish
profil.setPath = setPath
profil.isEnabled = function()
  return enabled
end
profil.peakRssKb = function()
  return max_rss
end
profil.rowCount = function()
  return rows
end
return profil
