local date = require("breviarium.date")
local directorium = require("breviarium.directorium")
local occurrence = require("breviarium.occurrence")
local buildMatutinumPreview, buildOfficePreview, buildCompletoriumPreview, buildLittleHourPreview, buildPrimaPreview
do
  local _obj_0 = require("breviarium.render.text")
  buildMatutinumPreview, buildOfficePreview, buildCompletoriumPreview, buildLittleHourPreview, buildPrimaPreview = _obj_0.buildMatutinumPreview, _obj_0.buildOfficePreview, _obj_0.buildCompletoriumPreview, _obj_0.buildLittleHourPreview, _obj_0.buildPrimaPreview
end
local office_hours = { }
office_hours.HOUR_COUNT = 8
office_hours.office = function(year, month, day, opts)
  local latin = opts.latin
  local version = opts.version
  directorium.setStore(opts.tabulae, latin)
  local progress = opts.progress
  local done_hours = 0
  local report
  report = function()
    done_hours = done_hours + 1
    if progress then
      return progress(done_hours, office_hours.HOUR_COUNT)
    end
  end
  local dayofweek = date.dayOfWeek(day, month, year)
  local weekname = date.getWeek(day, month, year, false, false)
  local sections = { }
  local matutinum_ok, matutinum_result = pcall(occurrence.today, latin, version, day, month, year, "Matutinum")
  if matutinum_ok and matutinum_result then
    matutinum_result.in_communi = opts.in_communi and true or false
    local matutinum_preview = buildMatutinumPreview(latin, matutinum_result, weekname, dayofweek, day, month, year)
    table.insert(sections, "--- Matutinum ---\n" .. tostring(matutinum_preview))
  end
  report()
  local ok, result = pcall(occurrence.today, latin, version, day, month, year, "Laudes")
  if ok and result then
    result.in_communi = opts.in_communi and true or false
    local preview = buildOfficePreview(latin, result, weekname, dayofweek, day, month, year, "Laudes")
    table.insert(sections, "--- Laudes ---\n" .. tostring(preview))
  end
  report()
  local prima_ok, prima_result = pcall(occurrence.today, latin, version, day, month, year, "Prima")
  if prima_ok and prima_result then
    prima_result.in_communi = opts.in_communi and true or false
    local prima_preview = buildPrimaPreview(latin, prima_result, weekname, dayofweek, day, month, year)
    table.insert(sections, "--- Prima ---\n" .. tostring(prima_preview))
  end
  report()
  local _list_0 = {
    "Tertia",
    "Sexta",
    "Nona"
  }
  for _index_0 = 1, #_list_0 do
    local hora = _list_0[_index_0]
    ok, result = pcall(occurrence.today, latin, version, day, month, year, hora)
    if ok and result then
      result.in_communi = opts.in_communi and true or false
      local preview = buildLittleHourPreview(latin, result, weekname, dayofweek, day, month, year, hora)
      table.insert(sections, "--- " .. tostring(hora) .. " ---\n" .. tostring(preview))
    end
    report()
  end
  ok, result = pcall(occurrence.today, latin, version, day, month, year, "Vespera")
  if ok and result then
    result.in_communi = opts.in_communi and true or false
    local preview = buildOfficePreview(latin, result, weekname, dayofweek, day, month, year, "Vespera")
    table.insert(sections, "--- Vesperæ ---\n" .. tostring(preview))
  end
  report()
  local compl_ok, compl_result = pcall(occurrence.today, latin, version, day, month, year, "Completorium")
  if compl_ok and compl_result then
    compl_result.in_communi = opts.in_communi and true or false
    local compl_preview = buildCompletoriumPreview(latin, compl_result, weekname, dayofweek, day, month, year)
    table.insert(sections, "--- Completorium ---\n" .. tostring(compl_preview))
  end
  report()
  local paschal = (weekname or ""):lower():find("pasc", 1, true) ~= nil
  for i = 1, #sections do
    local hname = sections[i]:match("^%-%-%- (%a+) %-%-%-")
    sections[i] = occurrence.processInlineAlleluias(sections[i], paschal)
    if occurrence.suppressAlleluiaRequired(weekname, dayofweek, hname) then
      sections[i] = occurrence.suppressAlleluia(sections[i])
    end
  end
  return sections
end
return office_hours
