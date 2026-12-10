local office_prefetch = { }
office_prefetch.percent = function(done, total)
  if not (total and total > 0) then
    return 0
  end
  local p = math.floor((tonumber(done) or 0) * 100 / total + 0.5)
  return math.max(0, math.min(100, p))
end
office_prefetch.formatLine = function(phase, done, total)
  return "P\t" .. tostring(phase) .. "\t" .. tostring(done) .. "\t" .. tostring(total)
end
office_prefetch.parseLine = function(line)
  local phase, done, total = tostring(line):match("^P\t([%w_]+)\t(%d+)\t(%d+)$")
  if not (phase) then
    return nil
  end
  return {
    phase = phase,
    done = tonumber(done),
    total = tonumber(total)
  }
end
office_prefetch.phaseLabel = function(phase)
  if phase == "cantus" then
    return "Officium cum cantu conficitur…"
  else
    return "Officium conficitur…"
  end
end
office_prefetch.plan = function(state)
  if state.running then
    return "running"
  end
  if not (state.text_fresh) then
    return "text"
  end
  if state.want_cantus and not state.cantus_fresh then
    return "cantus"
  end
  return "valid"
end
office_prefetch.dayKey = function(now)
  return string.format("%04d-%02d-%02d", now.year, now.month, now.day)
end
office_prefetch.secondsUntilMidnight = function(now)
  local elapsed = (now.hour or 0) * 3600 + (now.min or 0) * 60 + (now.sec or 0)
  return 86400 - elapsed
end
office_prefetch.keepNames = function(req)
  local keep = { }
  local name = req.path and req.path:match("[^/]+$")
  if name then
    keep[name] = true
  end
  if req.cantus_ctx and req.cantus_ctx.files_name then
    keep[req.cantus_ctx.files_name] = true
  end
  if req.with_cantus and req.year and req.month and req.day then
    keep[string.format("%04d-%02d-%02d.html", req.year, req.month, req.day)] = true
  end
  return keep
end
return office_prefetch
