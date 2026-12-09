local http = require("socket.http")
local ltn12 = require("ltn12")
local socket = require("socket")
local socketutil = require("socketutil")
local socket_url = require("socket.url")
local logger = require("logger")
local _ = require("gettext")
local net = { }
net.BLOCK_TIMEOUT = 20
net.TOTAL_TIMEOUT = 180
net.getToFile = function(url, dest_path, block_timeout, total_timeout)
  local parsed = socket_url.parse(url)
  if not (parsed and (parsed.scheme == "http" or parsed.scheme == "https")) then
    return nil, _("URL non sustentum")
  end
  logger.dbg("breviarium: GET", url, "->", dest_path)
  local file, open_err = io.open(dest_path, "wb")
  if not (file) then
    return nil, open_err or _("Fasciculus destinatus aperiri non potuit")
  end
  socketutil:set_timeout((block_timeout or net.BLOCK_TIMEOUT), (total_timeout or net.TOTAL_TIMEOUT))
  local request = {
    url = url,
    method = "GET",
    sink = ltn12.sink.file(file)
  }
  local code, _headers, status = socket.skip(1, http.request(request))
  socketutil:reset_timeout()
  if code == socketutil.TIMEOUT_CODE or code == socketutil.SSL_HANDSHAKE_CODE or code == socketutil.SINK_TIMEOUT_CODE then
    os.remove(dest_path)
    return nil, _("Tempus retis expletum")
  end
  if not (type(code) == "number") then
    os.remove(dest_path)
    logger.warn("breviarium: request failed", url, code, status)
    return nil, _("Error retis")
  end
  if not (code == 200) then
    os.remove(dest_path)
    return nil, _("Servitor errorem reddidit") .. " (" .. tostring(code) .. ")"
  end
  return true
end
return net