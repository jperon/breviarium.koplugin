local DocSettings = require("docsettings")
local Dispatcher = require("dispatcher")
local InfoMessage = require("ui/widget/infomessage")
local ReaderUI = require("apps/reader/readerui")
local NetworkMgr = require("ui/network/manager")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local ffiutil = require("ffi/util")
local logger = require("logger")
local _ = require("gettext")
local i18n = require("breviarium.i18n")
i18n.setTranslator(_)
local T = ffiutil.template
local shortError
shortError = function(detail)
  local first = (tostring(detail or ""):match("([^\n]*)")) or ""
  first = first:gsub("^%s+", "")
  if #first > 160 then
    first = (first:sub(1, 157)) .. "…"
  end
  return first
end
local fetch = require("breviarium_fetch")
local store = require("breviarium_store")
local sqlite = require("breviarium_store_sqlite")
local directorium = require("breviarium_directorium")
local occurrence = require("breviarium_occurrence")
local date = require("breviarium_date")
local calendarium = require("breviarium_calendarium")
local cantus_support = require("breviarium_cantus_support")
local cantus_context = require("breviarium.cantus_context")
local office_prefetch = require("breviarium.office_prefetch")
local profil = require("breviarium.profil")
local splitAll, rtrim
do
  local _obj_0 = require("breviarium_fileutil")
  splitAll, rtrim = _obj_0.splitAll, _obj_0.rtrim
end
local VERSION = "Rubrics 1960 - 1960"
local Breviarium = WidgetContainer:extend({
  name = "breviarium",
  is_doc_only = false
})
Breviarium.init = function(self)
  self.job = nil
  self.job_queue = { }
  self.wait = nil
  self.progress_dialog = nil
  self.ready_box = nil
  self.poll_func = nil
  self.prefetch_func = nil
  self.daily_func = nil
  self.prefetch_day = office_prefetch.dayKey(os.date("*t"))
  if self.ui.menu then
    self.ui.menu:registerToMainMenu(self)
  end
  self:onDispatcherRegisterActions()
  return self:schedulePrefetch()
end
Breviarium.onDispatcherRegisterActions = function(self)
  Dispatcher:registerAction("breviarium_show_today", {
    category = "none",
    event = "ShowToday",
    title = _("Officium"),
    general = true
  })
  return Dispatcher:registerAction("breviarium_show_calendarium", {
    category = "none",
    event = "ShowCalendarium",
    title = _("Calendarium"),
    general = true
  })
end
Breviarium.addToMainMenu = function(self, menu_items)
  self = self
  local items = {
    {
      text = _("Officium…"),
      keep_menu_open = false,
      callback = function()
        return self:onShowToday()
      end
    }
  }
  if cantus_support.available() then
    table.insert(items, {
      text = _("Officium cum cantu…"),
      keep_menu_open = false,
      callback = function()
        return self:onShowTodayCantus()
      end
    })
  end
  table.insert(items, {
    text = _("Officium crastinum…"),
    keep_menu_open = false,
    callback = function()
      return self:onShowTomorrow()
    end
  })
  table.insert(items, {
    text = _("Officium abscondite parare"),
    keep_menu_open = true,
    checked_func = function()
      return fetch.getPrefetchEnabled()
    end,
    callback = function()
      fetch.setPrefetchEnabled(not fetch.getPrefetchEnabled())
      return self:schedulePrefetch()
    end
  })
  table.insert(items, {
    text = _("Calendarium…"),
    keep_menu_open = false,
    callback = function()
      return self:onShowCalendarium()
    end
  })
  if cantus_support.available() then
    table.insert(items, {
      text = _("Cantus"),
      sub_item_table_func = function()
        return self:cantusMenuItems()
      end
    })
  end
  table.insert(items, {
    text_func = function()
      return self:updateMenuText()
    end,
    keep_menu_open = true,
    callback = function(touchmenu_instance)
      return self:onUpdateData(touchmenu_instance)
    end
  })
  table.insert(items, {
    text = _("Fons datorum (repositorium/ramus)…"),
    keep_menu_open = false,
    callback = function()
      return self:onEditRepoUrl()
    end
  })
  menu_items.breviarium = {
    text = _("Breviarium"),
    sorting_hint = "more_tools",
    sub_item_table = items
  }
end
Breviarium.openVersionOrderDialog = function(self)
  local items
  do
    local _accum_0 = { }
    local _len_0 = 1
    local _list_0 = cantus_support.orderedVersions()
    for _index_0 = 1, #_list_0 do
      local version = _list_0[_index_0]
      _accum_0[_len_0] = {
        text = version
      }
      _len_0 = _len_0 + 1
    end
    items = _accum_0
  end
  local SortWidget = require("ui/widget/sortwidget")
  local dialog = SortWidget:new({
    title = _("Ordo versionum"),
    item_table = items,
    callback = function()
      return cantus_support.setPrefs((function()
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #items do
          local item = items[_index_0]
          _accum_0[_len_0] = item.text
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)())
    end
  })
  return UIManager:show(dialog)
end
Breviarium.cantusMenuItems = function(self)
  return {
    {
      text = _("Horæ cum cantu"),
      sub_item_table_func = function()
        local hour_items = { }
        local _list_0 = cantus_support.HOURS
        for _index_0 = 1, #_list_0 do
          local entry = _list_0[_index_0]
          local id, label = entry[1], entry[2]
          table.insert(hour_items, {
            text = _(label),
            keep_menu_open = true,
            checked_func = function()
              return cantus_support.getHours()[id]
            end,
            callback = function()
              return cantus_support.toggleHour(id)
            end
          })
        end
        return hour_items
      end
    },
    {
      text = _("Ordo versionum…"),
      keep_menu_open = false,
      callback = function()
        return self:openVersionOrderDialog()
      end
    },
    {
      text = _("Ordinem restituere"),
      keep_menu_open = true,
      callback = function()
        return cantus_support.resetPrefs()
      end
    },
    {
      text = _("Versus et recitativa notare"),
      keep_menu_open = true,
      checked_func = function()
        return cantus_support.getRecitativa()
      end,
      callback = function()
        return cantus_support.toggleRecitativa()
      end
    }
  }
end
local winnerSourceIndex, htmlEscape, normalizeStanzaBreaks, spell1960, utf8UpperFirst, htmlizeLine, officeName, ruleLimitsOratio, temporaLine, hourTitle, expandGloria1, expandDominusVobiscum, specialConclusio, appendPrelude, buildMatutinumPreview, buildOfficePreview, buildCompletoriumPreview, buildLittleHourPreview, buildPrimaPreview
do
  local _obj_0 = require("breviarium.render.text")
  winnerSourceIndex, htmlEscape, normalizeStanzaBreaks, spell1960, utf8UpperFirst, htmlizeLine, officeName, ruleLimitsOratio, temporaLine, hourTitle, expandGloria1, expandDominusVobiscum, specialConclusio, appendPrelude, buildMatutinumPreview, buildOfficePreview, buildCompletoriumPreview, buildLittleHourPreview, buildPrimaPreview = _obj_0.winnerSourceIndex, _obj_0.htmlEscape, _obj_0.normalizeStanzaBreaks, _obj_0.spell1960, _obj_0.utf8UpperFirst, _obj_0.htmlizeLine, _obj_0.officeName, _obj_0.ruleLimitsOratio, _obj_0.temporaLine, _obj_0.hourTitle, _obj_0.expandGloria1, _obj_0.expandDominusVobiscum, _obj_0.specialConclusio, _obj_0.appendPrelude, _obj_0.buildMatutinumPreview, _obj_0.buildOfficePreview, _obj_0.buildCompletoriumPreview, _obj_0.buildLittleHourPreview, _obj_0.buildPrimaPreview
end
local htmlizeOffice, buildOfficeHtmlDocument
do
  local _obj_0 = require("breviarium.render.html")
  htmlizeOffice, buildOfficeHtmlDocument = _obj_0.htmlizeOffice, _obj_0.buildOfficeHtmlDocument
end
local office = require("breviarium.office_hours")
local office_cache = require("breviarium_office_cache")
Breviarium.showOfficeForDate = function(self, day, month, year, with_cantus)
  self:cancelPrefetch()
  self:closeReadyBox()
  local db_path = fetch.currentDbPath()
  if not (db_path) then
    UIManager:show(InfoMessage:new({
      text = _("Nondum ulla data breviarii — primum deprome.")
    }))
    return 
  end
  if with_cantus and not cantus_support.available() then
    UIManager:show(InfoMessage:new({
      text = _("Officium cum cantu praestari non potest: gabc deest.")
    }))
    return 
  end
  local req = self:officeRequest(day, month, year, with_cantus)
  if not (req) then
    UIManager:show(InfoMessage:new({
      text = _("Officium huius diei definiri non potuit.")
    }))
    return 
  end
  if office_cache.isFresh(req.path, req.cache_key) then
    fetch.setLastOfficePath(req.path, with_cantus)
    ReaderUI:showReader(req.path)
    return 
  end
  return self:requestOffice(req)
end
Breviarium.officeRequest = function(self, day, month, year, with_cantus)
  local db_path = fetch.currentDbPath()
  if not (db_path) then
    return nil
  end
  local cantus_ctx = nil
  local suffix = ""
  local title = _("Officium")
  if with_cantus then
    cantus_ctx = cantus_support.context()
    if not (cantus_ctx) then
      return nil
    end
    suffix = "-cantus"
    cantus_ctx.files_name = cantus_support.filesName(day, month, year, cantus_ctx.gabc_key)
    cantus_ctx.files_dir = fetch.getOfficeDir() .. "/" .. cantus_ctx.files_name
    title = _("Officium cum cantu")
  end
  local path = string.format("%s/%04d-%02d-%02d%s.html", fetch.getOfficeDir(), year, month, day, suffix)
  local cache_key = office_cache.officeKey(db_path)
  if not (cache_key) then
    return nil
  end
  if cantus_ctx then
    cantus_ctx.font = cantus_support.fontPx(DocSettings, path, fetch.getLastOfficePath(with_cantus))
    cantus_ctx.font_face = cantus_support.fontFace(DocSettings, path, fetch.getLastOfficePath(with_cantus))
    cache_key = cantus_support.cacheKey(cache_key, cantus_ctx)
  end
  return {
    day = day,
    month = month,
    year = year,
    with_cantus = with_cantus,
    db_path = db_path,
    path = path,
    cache_key = cache_key,
    cantus_ctx = cantus_ctx,
    title = title
  }
end
local PREFETCH_DELAY = 20
local POLL_INTERVAL = 1
local ffi = require("ffi")
pcall(ffi.cdef, "long read(int fd, void *buf, unsigned long count);")
local readAvailable
readAvailable = function(fd)
  local chunks = { }
  while true do
    local avail = ffiutil.getNonBlockingReadSize(fd)
    if not (avail and avail > 0) then
      break
    end
    local buf = ffi.new("char[?]", avail)
    local ok, n = pcall(function()
      return tonumber(ffi.C.read(fd, buf, avail))
    end)
    if not (ok and n and n > 0) then
      break
    end
    table.insert(chunks, ffi.string(buf, n))
    if n < avail then
      break
    end
  end
  return table.concat(chunks)
end
Breviarium.cancelRunningJob = function(self)
  local job = self.job
  if not (job) then
    return 
  end
  self.job = nil
  if self.poll_func then
    UIManager:unschedule(self.poll_func)
    self.poll_func = nil
  end
  ffiutil.terminateSubProcess(job.pid)
  local collect
  collect = function()
    if ffiutil.isSubProcessDone(job.pid) then
      if job.read_fd then
        ffiutil.readAllFromFD(job.read_fd)
      end
      job.read_fd = nil
    else
      return UIManager:scheduleIn(POLL_INTERVAL, collect)
    end
  end
  return UIManager:scheduleIn(POLL_INTERVAL, collect)
end
Breviarium.enqueueJob = function(self, req)
  local interrupted = false
  if self.job and self.job.req.path == req.path then
    if self.job.req.cache_key == req.cache_key then
      return 
    end
    self:cancelRunningJob()
    interrupted = true
  end
  for i = #self.job_queue, 1, -1 do
    local queued = self.job_queue[i]
    if queued.path == req.path then
      if queued.cache_key == req.cache_key then
        return 
      end
      table.remove(self.job_queue, i)
    end
  end
  if interrupted then
    return table.insert(self.job_queue, 1, req)
  else
    return table.insert(self.job_queue, req)
  end
end
Breviarium.pumpJobs = function(self)
  while not self.job and #self.job_queue > 0 do
    local req = table.remove(self.job_queue, 1)
    if office_cache.isFresh(req.path, req.cache_key) then
      self:onJobSuccess(req)
    else
      self:startJob(req)
      return 
    end
  end
end
Breviarium.startJob = function(self, req)
  os.remove(req.path .. ".tmp")
  local child
  child = function(pid, child_write_fd)
    profil.event("worker", "fork", "pid=" .. tostring(pid))
    pcall(cantus_support.protectFromOom)
    pcall(function()
      pcall(ffi.cdef, "int setpriority(int which, int who, int prio);")
      return ffi.C.setpriority(0, 0, 10)
    end)
    local write
    write = function(line)
      return ffiutil.writeToFD(child_write_fd, line, false)
    end
    local report
    report = function(phase, done, total)
      return write(office_prefetch.formatLine(phase, done, total) .. "\n")
    end
    local ok, value = xpcall((function()
      local handle = profil.start("worker", "sqlite-open")
      local data = sqlite.sqlite(req.db_path)
      if handle then
        profil.stop(handle, req.db_path)
      end
      local latin = store.sub(data, "web/www/horas/Latin")
      local tabulae = store.sub(data, "web/www/Tabulae")
      local progress
      progress = function(done, total)
        return report("text", done, total)
      end
      handle = profil.start("worker", "office-text")
      local sections = office.office(req.year, req.month, req.day, {
        latin = latin,
        tabulae = tabulae,
        version = VERSION,
        in_communi = req.with_cantus and true or false,
        progress = progress
      })
      if handle then
        profil.stop(handle, tostring(#sections) .. " sections")
      end
      local rank = nil
      if req.cantus_ctx then
        local day_ok, day_info = pcall(occurrence.today, latin, VERSION, req.day, req.month, req.year, "Laudes")
        if day_ok then
          rank = day_info and day_info.rank or nil
        else
          logger.warn("breviarium: rang du jour non résolu : " .. tostring(tostring(day_info)))
        end
      end
      data:close()
      if not (#sections > 0) then
        error("nulla sectio officii")
      end
      local doc_title = T(_("%1 — %2"), req.title, string.format("%04d-%02d-%02d", req.year, req.month, req.day))
      local office_text = table.concat(sections, "\n\n")
      local opts = nil
      if req.cantus_ctx then
        handle = profil.start("worker", "conditions")
        req.cantus_ctx.conditions = cantus_context.forOffice(office_text, req.day, req.month, req.year, rank)
        if handle then
          profil.stop(handle, "rang=" .. tostring(tostring(rank)))
        end
        handle = profil.start("worker", "cantus-setup")
        cantus_support.openLookup(req.cantus_ctx)
        local callbacks = {
          chant = cantus_support.makeChant(req.cantus_ctx, req.cantus_ctx.files_dir, req.cantus_ctx.files_name),
          psalmChant = cantus_support.makePsalmChant(req.cantus_ctx, req.cantus_ctx.files_dir, req.cantus_ctx.files_name),
          invitatoriumChant = cantus_support.makeInvitatoriumChant(req.cantus_ctx, req.cantus_ctx.files_dir, req.cantus_ctx.files_name)
        }
        local counted = cantus_support.wrapProgress(office_text, callbacks, function(done, total)
          return report("cantus", done, total)
        end)
        opts = {
          chant = counted.chant,
          psalmChant = counted.psalmChant,
          invitatoriumChant = counted.invitatoriumChant,
          convertWord = cantus_support.orthography()
        }
        if handle then
          profil.stop(handle, tostring(counted.total) .. " unités")
        end
      end
      handle = profil.start("worker", "htmlize")
      local html = buildOfficeHtmlDocument(doc_title, htmlizeOffice(office_text, opts), req.cache_key)
      if handle then
        profil.stop(handle, tostring(#html) .. " octets")
      end
      if req.cantus_ctx then
        cantus_support.closeLookup(req.cantus_ctx)
      end
      handle = profil.start("worker", "write")
      local tmp = req.path .. ".tmp"
      local f, ferr = io.open(tmp, "w")
      if not (f) then
        error("Nequit scribi " .. tostring(tmp) .. ": " .. tostring(tostring(ferr)))
      end
      f:write(html)
      f:close()
      if not (os.rename(tmp, req.path)) then
        os.remove(tmp)
        error("Nequit renominari " .. tostring(tmp))
      end
      if handle then
        profil.stop(handle)
      end
      if req.cantus_ctx then
        cantus_support.purgeStaleFiles(fetch.getOfficeDir(), req.day, req.month, req.year, req.cantus_ctx.files_name)
      end
      profil.event("worker", "done", "pic RSS " .. tostring(profil.peakRssKb()) .. " Ko")
      profil.finish()
      return true
    end), function(err)
      return debug.traceback(tostring(err), 2)
    end)
    if ok then
      return write("OK\n")
    else
      profil.event("worker", "error", value)
      profil.finish()
      return write("ERR\n" .. tostring(value) .. "\n")
    end
  end
  local pid, read_fd = ffiutil.runInSubProcess(child, true)
  if not (pid) then
    logger.warn("breviarium: sous-processus non lancé : " .. tostring(tostring(read_fd)))
    self:onJobError(req, tostring(read_fd))
    return 
  end
  self.job = {
    pid = pid,
    read_fd = read_fd,
    req = req,
    buffer = "",
    phase = "text",
    done = 0,
    total = 0
  }
  self.poll_func = function()
    return self:pollJob()
  end
  UIManager:scheduleIn(0.2, self.poll_func)
  return self:updateProgressDialog()
end
Breviarium.pollJob = function(self)
  local job = self.job
  if not (job) then
    return 
  end
  self.poll_func = nil
  job.buffer = job.buffer .. readAvailable(job.read_fd)
  self:consumeProgress(job)
  if ffiutil.isSubProcessDone(job.pid) then
    job.buffer = job.buffer .. ffiutil.readAllFromFD(job.read_fd)
    job.read_fd = nil
    self:finishJob(job)
    return 
  end
  self.poll_func = function()
    return self:pollJob()
  end
  return UIManager:scheduleIn(POLL_INTERVAL, self.poll_func)
end
Breviarium.consumeProgress = function(self, job)
  while true do
    local nl = job.buffer:find("\n", 1, true)
    if not (nl) then
      break
    end
    local line = job.buffer:sub(1, nl - 1)
    local parsed = office_prefetch.parseLine(line)
    if not (parsed) then
      break
    end
    job.phase = parsed.phase
    job.done = parsed.done
    job.total = parsed.total
    job.buffer = job.buffer:sub(nl + 1)
  end
  return self:updateProgressDialog()
end
Breviarium.finishJob = function(self, job)
  self.job = nil
  self.poll_func = nil
  local state = job.buffer:match("^([A-Z]+)\n")
  local detail = state and job.buffer:sub(#state + 2) or job.buffer
  local req = job.req
  if state == "OK" then
    office_cache.prepareSidecar(DocSettings, req.path, fetch.getLastOfficePath(req.with_cantus))
    fetch.setLastOfficePath(req.path, req.with_cantus)
    local keep = office_prefetch.keepNames(req)
    fetch.purgeOldOffices(fetch.getOfficeDir(), os.time(), 3 * 24 * 3600, keep)
    self:onJobSuccess(req)
  else
    local message = state == "ERR" and detail or _("Subprocessus sine exitu.")
    logger.warn("breviarium: generatio officii defecit (" .. tostring(req.path) .. ") : " .. tostring(tostring(message)))
    self:onJobError(req, message)
  end
  return self:pumpJobs()
end
Breviarium.onJobSuccess = function(self, req)
  if req.background and req.then_cantus then
    local cantus_req = self:officeRequest(req.day, req.month, req.year, true)
    if cantus_req and not office_cache.isFresh(cantus_req.path, cantus_req.cache_key) then
      cantus_req.background = true
      self:enqueueJob(cantus_req)
    end
  end
  return self:satisfyWait(req)
end
Breviarium.satisfyWait = function(self, req)
  local wait = self.wait
  if not (wait and wait.path == req.path and wait.cache_key == req.cache_key) then
    return 
  end
  self.wait = nil
  self:closeProgressDialog()
  if wait.dismissed then
    return self:proposeOpenOffice(wait)
  else
    self:closeReadyBox()
    return ReaderUI:showReader(req.path)
  end
end
Breviarium.closeReadyBox = function(self)
  local box = self.ready_box
  if not (box) then
    return 
  end
  self.ready_box = nil
  return UIManager:close(box)
end
Breviarium.proposeOpenOffice = function(self, wait)
  local ConfirmBox = require("ui/widget/confirmbox")
  local box = nil
  box = ConfirmBox:new({
    text = T(_("%1 paratum est."), wait.title),
    ok_text = _("Aperi"),
    cancel_text = _("Postea"),
    ok_callback = function()
      if self.ready_box == box then
        self.ready_box = nil
      end
      return ReaderUI:showReader(wait.path)
    end,
    cancel_callback = function()
      if self.ready_box == box then
        self.ready_box = nil
      end
    end
  })
  self.ready_box = box
  return UIManager:show(box)
end
Breviarium.onJobError = function(self, req, message)
  local wait = self.wait
  if not (wait and wait.path == req.path and wait.cache_key == req.cache_key) then
    return 
  end
  self.wait = nil
  self:closeProgressDialog()
  if not (wait.dismissed) then
    return UIManager:show(InfoMessage:new({
      text = _("Officium huius diei definiri non potuit.") .. "\n" .. shortError(message)
    }))
  end
end
Breviarium.requestOffice = function(self, req)
  self.wait = {
    path = req.path,
    cache_key = req.cache_key,
    title = req.title,
    dismissed = false
  }
  self:enqueueJob(req)
  self:showProgressDialog()
  self:pumpJobs()
  return self:updateProgressDialog()
end
Breviarium.progressText = function(self)
  local job = self.job
  if not (job) then
    return _("Officium conficitur…")
  end
  local pct = office_prefetch.percent(job.done, job.total)
  local label = _(office_prefetch.phaseLabel(job.phase))
  local text = T(tostring(label) .. " %1 %", pct)
  if job.total > 0 then
    text = tostring(text) .. " (" .. tostring(job.done) .. "/" .. tostring(job.total) .. ")"
  end
  return text
end
Breviarium.showProgressDialog = function(self)
  if self.progress_dialog then
    return 
  end
  local dialog = nil
  dialog = InfoMessage:new({
    text = self:progressText(),
    dismiss_callback = function()
      if self.wait then
        self.wait.dismissed = true
      end
      if self.progress_dialog == dialog then
        self.progress_dialog = nil
      end
    end
  })
  self.progress_dialog = dialog
  return UIManager:show(dialog)
end
Breviarium.updateProgressDialog = function(self)
  local dialog = self.progress_dialog
  if not (dialog) then
    return 
  end
  local text = self:progressText()
  if dialog.text == text then
    return 
  end
  dialog:free()
  dialog.text = text
  dialog:init()
  return UIManager:setDirty(dialog, "ui")
end
Breviarium.closeProgressDialog = function(self)
  local dialog = self.progress_dialog
  if not (dialog) then
    return 
  end
  self.progress_dialog = nil
  dialog.dismiss_callback = nil
  return UIManager:close(dialog)
end
Breviarium.cancelPrefetch = function(self)
  if self.prefetch_func then
    UIManager:unschedule(self.prefetch_func)
    self.prefetch_func = nil
  end
end
Breviarium.cancelDailyPrefetch = function(self)
  if self.daily_func then
    UIManager:unschedule(self.daily_func)
    self.daily_func = nil
  end
end
Breviarium.scheduleDailyPrefetch = function(self)
  self:cancelDailyPrefetch()
  if not (fetch.getPrefetchEnabled()) then
    return 
  end
  self.daily_func = function()
    self.daily_func = nil
    self:prefetchToday()
    return self:scheduleDailyPrefetch()
  end
  return UIManager:scheduleIn(office_prefetch.secondsUntilMidnight(os.date("*t")), self.daily_func)
end
Breviarium.schedulePrefetch = function(self)
  self:cancelPrefetch()
  if fetch.getPrefetchEnabled() then
    self.prefetch_func = function()
      return self:prefetchToday()
    end
    UIManager:scheduleIn(PREFETCH_DELAY, self.prefetch_func)
  end
  return self:scheduleDailyPrefetch()
end
Breviarium.onResume = function(self)
  self:scheduleDailyPrefetch()
  if not (fetch.getPrefetchEnabled()) then
    return 
  end
  local today = office_prefetch.dayKey(os.date("*t"))
  if self.prefetch_day == today then
    return 
  end
  self:cancelPrefetch()
  return self:prefetchToday()
end
Breviarium.prefetchToday = function(self)
  self.prefetch_func = nil
  self.prefetch_day = office_prefetch.dayKey(os.date("*t"))
  if self.job or #self.job_queue > 0 then
    return 
  end
  if not (fetch.currentDbPath()) then
    return 
  end
  local today = os.date("*t")
  local text_req = self:officeRequest(today.day, today.month, today.year, false)
  if not (text_req) then
    return 
  end
  if not office_cache.isFresh(text_req.path, text_req.cache_key) then
    text_req.background = true
    text_req.then_cantus = true
    self:enqueueJob(text_req)
    self:pumpJobs()
    return 
  end
  local cantus_req = self:officeRequest(today.day, today.month, today.year, true)
  if not (cantus_req) then
    return 
  end
  if office_cache.isFresh(cantus_req.path, cantus_req.cache_key) then
    return 
  end
  cantus_req.background = true
  self:enqueueJob(cantus_req)
  return self:pumpJobs()
end
Breviarium.showOfficeForDay = function(self, dayOffset, with_cantus)
  local target = os.date("*t", os.time() + dayOffset * 86400)
  return self:showOfficeForDate(target.day, target.month, target.year, with_cantus)
end
Breviarium.onShowToday = function(self)
  return self:showOfficeForDay(0)
end
Breviarium.onShowTodayCantus = function(self)
  return self:showOfficeForDay(0, true)
end
Breviarium.onShowTomorrow = function(self)
  return self:showOfficeForDay(1)
end
Breviarium.dayInfo = function(self, latin, day, month, year)
  local ok, result = pcall(occurrence.today, latin, VERSION, day, month, year, "Laudes")
  if not (ok and result) then
    return nil
  end
  local winner_name = officeName(result.winnerRankText, result.winner)
  local dayofweek = date.dayOfWeek(day, month, year)
  local ctx = {
    version = VERSION,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    hora = "Laudes"
  }
  local degree_ok, degree = pcall(occurrence.decideRankName, latin, ctx, result.winner, result.rank, dayofweek, "Laudes")
  degree = (degree_ok and degree and degree ~= "" and degree) or nil
  local commem = nil
  if result.commemoratio and result.commemoratio ~= "" and not result.commemorationHiddenAtVespers then
    commem = officeName(result.commemoratioRankText, result.commemoratio)
  end
  return {
    name = winner_name,
    degree = degree,
    commem = commem
  }
end
local buildCalendariumWidget
buildCalendariumWidget = function(layout, on_close)
  local InputContainer = require("ui/widget/container/inputcontainer")
  local FrameContainer = require("ui/widget/container/framecontainer")
  local CenterContainer = require("ui/widget/container/centercontainer")
  local VerticalGroup = require("ui/widget/verticalgroup")
  local HorizontalGroup = require("ui/widget/horizontalgroup")
  local TextBoxWidget = require("ui/widget/textboxwidget")
  local Font = require("ui/font")
  local Geom = require("ui/geometry")
  local GestureRange = require("ui/gesturerange")
  local Blitbuffer = require("ffi/blitbuffer")
  local Size = require("ui/size")
  local Device = require("device")
  local Screen = Device.screen
  local screen_w = Screen:getWidth()
  local screen_h = Screen:getHeight()
  local n_cols = layout.n_cols or 7
  local n_rows = layout.week_columns and 7 or #layout.week_rows
  local nav_h = math.floor(screen_h * 0.08)
  local grid_h = nil
  local header_h = nil
  if layout.week_columns then
    grid_h = screen_h - nav_h
    header_h = 0
  else
    header_h = math.floor(screen_h * 0.05)
    grid_h = screen_h - nav_h - header_h
  end
  local cell_w = math.floor(screen_w / n_cols)
  local cell_h = math.floor(grid_h / n_rows)
  local makeCell
  makeCell = function(text, w, h, callback, opts)
    opts = opts or { }
    w = math.max(w, 1)
    h = math.max(h, 1)
    local label = TextBoxWidget:new({
      text = text or "",
      face = Font:getFace("cfont", opts.font_size or 16),
      bold = opts.bold,
      fgcolor = opts.fgcolor or Blitbuffer.COLOR_BLACK,
      width = math.max(w - 2 * Size.padding.small, 1),
      alignment = "center"
    })
    local inner = CenterContainer:new({
      dimen = Geom:new({
        w = w,
        h = h
      }),
      label
    })
    local framed = FrameContainer:new({
      width = w,
      height = h,
      background = Blitbuffer.COLOR_WHITE,
      bordersize = opts.bordersize or 0,
      padding = Size.padding.small,
      margin = 0,
      inner
    })
    local cell = InputContainer:new({
      dimen = Geom:new({
        w = w,
        h = h
      }),
      framed
    })
    if callback then
      cell.ges_events = {
        Tap = {
          GestureRange:new({
            ges = "tap",
            range = cell.dimen
          })
        }
      }
      cell.onTap = function()
        return callback()
      end, true
    end
    return cell
  end
  local navButton
  navButton = function(spec, width, font_size)
    return makeCell(spec.text, width, nav_h, spec.callback, {
      font_size = font_size
    })
  end
  local close_w = math.floor(screen_w * 0.12)
  local arrow_w = math.floor(screen_w * 0.10)
  local title_w = screen_w - 2 * arrow_w - close_w
  local nav_row = HorizontalGroup:new({
    navButton(layout.nav.prev, arrow_w, 20),
    navButton(layout.nav.title, title_w, 20),
    navButton(layout.nav.next, arrow_w, 20),
    makeCell("✕", close_w, nav_h, on_close, {
      font_size = 20
    })
  })
  local weekday_group = nil
  if not (layout.week_columns) then
    weekday_group = HorizontalGroup:new({ })
    local _list_0 = layout.weekday_row
    for _index_0 = 1, #_list_0 do
      local wd = _list_0[_index_0]
      table.insert(weekday_group, makeCell(wd.text, cell_w, header_h, nil, {
        font_size = 10
      }))
    end
  end
  local day_font = 12
  local today = os.date("*t")
  local today_ydays = date.dateToYdays(today.day, today.month, today.year)
  local day_fgcolor
  day_fgcolor = function(cell)
    local cell_ydays = date.dateToYdays(cell.day, cell.month, cell.year)
    return (cell_ydays < today_ydays and Blitbuffer.COLOR_DARK_GRAY) or Blitbuffer.COLOR_BLACK
  end
  local zone_h = math.max((math.floor(cell_h * 0.3)), 1)
  local commem_h = math.max((cell_h - 2 * zone_h), 1)
  local zone_w = math.max((cell_w - 2 * Size.padding.small), 1)
  local dayButton
  dayButton = function(cell)
    local fg = day_fgcolor(cell)
    local top = TextBoxWidget:new({
      text = cell.top or "",
      face = Font:getFace("cfont", 14),
      bold = true,
      fgcolor = fg,
      width = zone_w,
      height = zone_h * 1.5,
      alignment = "center"
    })
    local degree = TextBoxWidget:new({
      text = cell.degree or "",
      face = Font:getFace("cfont", day_font),
      fgcolor = fg,
      width = zone_w,
      height = zone_h * .5,
      height_overflow_show_ellipsis = true,
      alignment = "center"
    })
    local commem = TextBoxWidget:new({
      text = cell.commem or "",
      face = Font:getFace("cfont", day_font),
      fgcolor = Blitbuffer.COLOR_GRAY_6,
      width = zone_w,
      height = commem_h,
      height_overflow_show_ellipsis = true,
      alignment = "center"
    })
    local inner = VerticalGroup:new({
      top,
      degree,
      commem
    })
    local framed = FrameContainer:new({
      width = cell_w,
      height = cell_h,
      background = Blitbuffer.COLOR_WHITE,
      bordersize = Size.border.thin,
      padding = Size.padding.small,
      margin = 0,
      inner
    })
    local widget = InputContainer:new({
      dimen = Geom:new({
        w = cell_w,
        h = cell_h
      }),
      framed
    })
    if cell.callback then
      widget.ges_events = {
        Tap = {
          GestureRange:new({
            ges = "tap",
            range = widget.dimen
          })
        }
      }
      widget.onTap = function()
        return cell.callback()
      end, true
    end
    if cell.hold_callback then
      widget.ges_events = widget.ges_events or { }
      widget.ges_events.Hold = {
        GestureRange:new({
          ges = "hold",
          range = widget.dimen
        })
      }
      widget.onHold = function()
        return cell.hold_callback()
      end, true
    end
    return widget
  end
  local week_groups = { }
  if layout.week_columns then
    local col1_cells = { }
    local _list_0 = layout.week_columns[1]
    for _index_0 = 1, #_list_0 do
      local cell = _list_0[_index_0]
      table.insert(col1_cells, dayButton(cell))
    end
    local col1 = VerticalGroup:new(col1_cells)
    local col2_cells = { }
    local _list_1 = layout.week_columns[2]
    for _index_0 = 1, #_list_1 do
      local cell = _list_1[_index_0]
      table.insert(col2_cells, dayButton(cell))
    end
    local col2 = VerticalGroup:new(col2_cells)
    table.insert(week_groups, HorizontalGroup:new({
      col1,
      col2
    }))
  else
    local _list_0 = layout.week_rows
    for _index_0 = 1, #_list_0 do
      local week = _list_0[_index_0]
      local week_cells = { }
      for _index_1 = 1, #week do
        local cell = week[_index_1]
        table.insert(week_cells, dayButton(cell))
      end
      table.insert(week_groups, HorizontalGroup:new(week_cells))
    end
  end
  local grid = VerticalGroup:new({ })
  for _index_0 = 1, #week_groups do
    local wg = week_groups[_index_0]
    table.insert(grid, wg)
  end
  local content_items = {
    nav_row
  }
  if weekday_group then
    table.insert(content_items, weekday_group)
  end
  table.insert(content_items, grid)
  local content = VerticalGroup:new(content_items)
  local frame = FrameContainer:new({
    width = screen_w,
    height = screen_h,
    background = Blitbuffer.COLOR_WHITE,
    bordersize = 0,
    padding = 0,
    margin = 0,
    content
  })
  local widget = InputContainer:new({
    covers_fullscreen = true,
    dimen = Geom:new({
      x = 0,
      y = 0,
      w = screen_w,
      h = screen_h
    }),
    frame
  })
  widget.onClose = function()
    return on_close()
  end
  if Device:hasKeys() then
    widget.key_events = widget.key_events or { }
    widget.key_events.Close = {
      {
        Device.input.group.Back
      }
    }
  end
  if Device:isTouchDevice() then
    widget.ges_events = widget.ges_events or { }
  end
  return widget
end
Breviarium.showCalendarium = function(self, start_year, start_month, start_day)
  local db_path = fetch.currentDbPath()
  if not (db_path) then
    UIManager:show(InfoMessage:new({
      text = _("Nondum ulla data breviarii — primum deprome.")
    }))
    return 
  end
  local data = sqlite.sqlite(db_path)
  local latin = store.sub(data, "web/www/horas/Latin")
  local tabulae = store.sub(data, "web/www/Tabulae")
  directorium.setStore(tabulae, latin)
  local cells = calendarium.buildBiweeklyGrid(start_day, start_month, start_year, start_month, start_year)
  local day_infos = { }
  for i, cell in ipairs(cells) do
    local ok, info = pcall((function()
      local _base_0 = self
      local _fn_0 = _base_0.dayInfo
      return function(...)
        return _fn_0(_base_0, ...)
      end
    end)(), latin, cell.day, cell.month, cell.year)
    day_infos[i] = ok and info or nil
  end
  data:close()
  local widget
  local on_pick
  on_pick = function(day, pmonth, pyear)
    UIManager:close(widget)
    return self:showOfficeForDate(day, pmonth, pyear)
  end
  local on_hold = nil
  if cantus_support.available() then
    on_hold = function(day, pmonth, pyear)
      UIManager:close(widget)
      return self:showOfficeForDate(day, pmonth, pyear, true)
    end
  end
  local on_prev
  on_prev = function()
    UIManager:close(widget)
    local prev = calendarium.prevBiweekly(start_day, start_month, start_year)
    return self:showCalendarium(prev.year, prev.month, prev.day)
  end
  local on_next
  on_next = function()
    UIManager:close(widget)
    local nxt = calendarium.nextBiweekly(start_day, start_month, start_year)
    return self:showCalendarium(nxt.year, nxt.month, nxt.day)
  end
  local on_close
  on_close = function()
    return UIManager:close(widget)
  end
  local layout = calendarium.buildRows(start_year, start_month, cells, day_infos, on_pick, on_prev, on_next, 2, on_hold)
  widget = buildCalendariumWidget(layout, on_close)
  return UIManager:show(widget)
end
Breviarium.onShowCalendarium = function(self)
  local today = os.date("*t")
  local dow = date.dayOfWeek(today.day, today.month, today.year)
  local start_day = today.day - dow
  local start_month = today.month
  local start_year = today.year
  if start_day <= 0 then
    start_month = today.month - 1
    if start_month < 1 then
      start_month = 12
      start_year = today.year - 1
    end
    start_day = calendarium.daysInMonth(start_month, start_year) + start_day
  end
  return self:showCalendarium(start_year, start_month, start_day)
end
Breviarium.updateMenuText = function(self)
  local status = fetch.status()
  if not (status) then
    return _("Depromere data…")
  end
  local days = math.floor((os.time() - status.fetched_at) / (24 * 60 * 60))
  if days < 1 then
    return _("Renovare data (hodie parata)")
  elseif days == 1 then
    return _("Renovare data (heri parata)")
  else
    return T(_("Renovare data (parata ante %1 dies)"), days)
  end
end
Breviarium.onUpdateData = function(self, touchmenu_instance)
  return NetworkMgr:runWhenOnline(function()
    return Trapper:wrap(function()
      local ok, err = fetch.update(function(msg)
        return Trapper:info(msg)
      end)
      Trapper:clear()
      if touchmenu_instance then
        touchmenu_instance:updateItems()
      end
      if ok then
        return UIManager:show(InfoMessage:new({
          text = _("Data breviarii renovata sunt.")
        }))
      else
        return UIManager:show(InfoMessage:new({
          text = err or _("Renovatio defecit.")
        }))
      end
    end)
  end)
end
Breviarium.onEditRepoUrl = function(self)
  local InputDialog = require("ui/widget/inputdialog")
  local dialog
  dialog = InputDialog:new({
    title = _("Fons datorum divinum-officium"),
    description = _("URL .zip repositorii/rami — vacuum ut ad principale (master) fontis officialis redeas."),
    input = fetch.getZipUrl(),
    buttons = {
      {
        {
          text = _("Omitte"),
          id = "close",
          callback = function()
            return UIManager:close(dialog)
          end
        },
        {
          text = _("Serva"),
          is_enter_default = true,
          callback = function()
            local url = dialog:getInputText()
            UIManager:close(dialog)
            fetch.setZipUrl(url)
            return UIManager:show(InfoMessage:new({
              text = _("Fons mutatus est. Data novo fonte renovanda sunt.")
            }))
          end
        }
      }
    }
  })
  UIManager:show(dialog)
  return dialog:onShowKeyboard()
end
return Breviarium
