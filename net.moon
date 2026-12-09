-- Thin HTTP layer over LuaSocket, with the timeout handling KOReader expects.

http = require "socket.http"
ltn12 = require "ltn12"
socket = require "socket"
socketutil = require "socketutil"
socket_url = require "socket.url"
logger = require "logger"
_ = require "gettext"

net = {}

net.BLOCK_TIMEOUT = 20
net.TOTAL_TIMEOUT = 180

-- Streams the response body straight to disk, so a multi-megabyte archive
-- never has to sit fully in memory. Returns true, or nil plus a
-- human-readable message.
net.getToFile = (url, dest_path, block_timeout, total_timeout) ->
    parsed = socket_url.parse url
    unless parsed and (parsed.scheme == "http" or parsed.scheme == "https")
        return nil, _("URL non sustentum")

    logger.dbg "breviarium: GET", url, "->", dest_path
    file, open_err = io.open dest_path, "wb"
    unless file
        return nil, open_err or _("Fasciculus destinatus aperiri non potuit")

    socketutil\set_timeout (block_timeout or net.BLOCK_TIMEOUT),
        (total_timeout or net.TOTAL_TIMEOUT)
    request = {
        :url
        method: "GET"
        sink: ltn12.sink.file file
    }
    code, _headers, status = socket.skip 1, http.request request
    socketutil\reset_timeout!

    if code == socketutil.TIMEOUT_CODE or code == socketutil.SSL_HANDSHAKE_CODE or
            code == socketutil.SINK_TIMEOUT_CODE
        os.remove dest_path
        return nil, _("Tempus retis expletum")
    unless type(code) == "number"
        os.remove dest_path
        logger.warn "breviarium: request failed", url, code, status
        return nil, _("Error retis")
    unless code == 200
        os.remove dest_path
        return nil, _("Servitor errorem reddidit") .. " (" .. tostring(code) .. ")"

    true

net
