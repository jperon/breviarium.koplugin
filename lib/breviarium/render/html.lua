local htmlEscape, normalizeStanzaBreaks, htmlizeLine
do
  local _obj_0 = require("breviarium.render.text")
  htmlEscape, normalizeStanzaBreaks, htmlizeLine = _obj_0.htmlEscape, _obj_0.normalizeStanzaBreaks, _obj_0.htmlizeLine
end
local cantus = require("breviarium.render.cantus")
local psalmodia = require("breviarium.render.psalmodia")
local invitatorium = require("breviarium.render.invitatorium")
local html = { }
local OFFICE_CSS = [[<style>
.ri{color:red;font-style:italic}
.w{font-size:82%}
.c{font-size:113%;color:#c05050}
.s{font-size:82%;font-style:italic}
.rd{color:red}
.rb{color:#6b6bd6}
.rg{color:gray}
.m{color:#c05050}
em{font-size:63%;color:red}
b{font-weight:bold}
i{font-style:italic}
p{text-indent:0;margin:0.45em 0 0 0;padding-left:0;padding-right:0}
blockquote,stanza,v{text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0}
.cantus{text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0;width:100%}
.cantus{margin-top:0.45em}
p.psalm-verse,.cantus.psalm-verse{margin-top:0}
.cantus img{display:block;width:100%;max-width:100%;height:auto;max-height:none;margin:0;padding:0}
</style>]]
local convertWords
convertWords = function(html, convert)
  local known = { }
  local out = { }
  local word = { }
  local flush
  flush = function()
    if #word == 0 then
      return 
    end
    local text = table.concat(word)
    local _update_0 = text
    known[_update_0] = known[_update_0] or convert(text)
    out[#out + 1] = known[text]
    word = { }
  end
  local i = 1
  while i <= #html do
    local piece = html:match("^<[^>]*>", i)
    local inline = piece and piece:match("^</?[bi]>$")
    if not (piece) then
      piece = html:match("^[^<%s]+", i)
      inline = piece ~= nil
    end
    piece = piece or ((html:match("^%s+", i)) or html:sub(i, i))
    if inline then
      word[#word + 1] = piece
    else
      flush()
      out[#out + 1] = piece
    end
    i = i + #piece
  end
  flush()
  return table.concat(out)
end
local htmlizeOffice
htmlizeOffice = function(text, opts)
  local tokens = nil
  if opts and opts.invitatoriumChant then
    local replaced = invitatorium.replace(text, opts.invitatoriumChant)
    text = replaced.text
    tokens = replaced.tokens
  end
  if opts and opts.psalmChant then
    local replaced = psalmodia.replace(text, opts.psalmChant)
    text = replaced.text
    tokens = tokens or { }
    for token, value in pairs(replaced.tokens) do
      tokens[token] = value
    end
  end
  if opts and opts.chant then
    local replaced = cantus.replace(text, opts.chant)
    text = replaced.text
    tokens = tokens or { }
    for token, value in pairs(replaced.tokens) do
      tokens[token] = value
    end
  end
  text = normalizeStanzaBreaks(text)
  local out = { }
  local seen_hora = false
  for block in (text .. "\n\n"):gmatch("(.-)\n\n") do
    local _continue_0 = false
    repeat
      local block_lines
      do
        local _accum_0 = { }
        local _len_0 = 1
        for line in block:gmatch("[^\n]+") do
          _accum_0[_len_0] = line
          _len_0 = _len_0 + 1
        end
        block_lines = _accum_0
      end
      if #block_lines == 0 then
        _continue_0 = true
        break
      end
      local hora_title = block_lines[1]:match("^%-%-%- (.+) %-%-%-$")
      if hora_title then
        table.remove(block_lines, 1)
        if seen_hora then
          table.insert(out, "<div style=\"page-break-before:always\"></div>")
        end
        seen_hora = true
        local day_title = block_lines[1]
        if day_title and not day_title:match("^%[.+%]$") then
          table.remove(block_lines, 1)
          table.insert(out, "<p><span class=\"rd\">" .. tostring(htmlizeLine(day_title)) .. "</span></p>")
        end
        local info_line = block_lines[1] and block_lines[1]:match("^[TSC][^:%s]*:%s+.+$")
        if info_line then
          table.remove(block_lines, 1)
          table.insert(out, "<p><span class=\"s m\">" .. tostring(htmlizeLine(info_line)) .. "</span></p>")
        end
        table.insert(out, "<h2><span class=\"c\">" .. tostring(htmlEscape(hora_title)) .. "</span></h2>")
      end
      local emit_section_title
      emit_section_title = function(title)
        if title:match("{omittitur}$") then
          return table.insert(out, "<p><em>" .. tostring(htmlEscape(title)) .. "</em></p>")
        else
          local base, comment = title:match("^(.-)%s*({.+})$")
          if comment then
            return table.insert(out, "<h3><span class=\"ri\">" .. tostring(htmlEscape(base)) .. "</span> <em>" .. tostring(htmlEscape(comment)) .. "</em></h3>")
          else
            return table.insert(out, "<h3><span class=\"ri\">" .. tostring(htmlEscape(title)) .. "</span></h3>")
          end
        end
      end
      while block_lines[1] and block_lines[1]:match("^%[(.+)%]$") do
        emit_section_title(block_lines[1]:match("^%[(.+)%]$"))
        table.remove(block_lines, 1)
      end
      local merged = { }
      local pending = nil
      for _index_0 = 1, #block_lines do
        local line = block_lines[_index_0]
        if line:sub(-1) == "~" then
          pending = (pending or "") .. line:sub(1, -2) .. " "
        else
          table.insert(merged, (pending or "") .. line)
          pending = nil
        end
      end
      if pending and pending ~= "" then
        table.insert(merged, pending)
      end
      block_lines = merged
      if #block_lines > 0 then
        local styled = { }
        local flush_paragraph
        flush_paragraph = function()
          if #styled == 0 then
            return 
          end
          table.insert(out, "<p>" .. tostring(table.concat(styled, "<br/>")) .. "</p>")
          styled = { }
        end
        for _index_0 = 1, #block_lines do
          local line = block_lines[_index_0]
          local token = tokens and tokens[line]
          if token then
            flush_paragraph()
            table.insert(out, token)
          else
            table.insert(styled, (htmlizeLine(line)))
          end
        end
        flush_paragraph()
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  html = table.concat(out, "\n")
  if opts and opts.convertWord then
    return convertWords(html, opts.convertWord)
  end
  return html
end
local buildOfficeHtmlDocument
buildOfficeHtmlDocument = function(title, body_html, key)
  local key_meta = ""
  if key then
    key_meta = "<meta name=\"breviarium-key\" content=\"" .. tostring(htmlEscape(key)) .. "\"/>"
  end
  return "<!DOCTYPE html><html lang=\"la\"><head><meta charset=\"utf-8\"/>" .. tostring(key_meta) .. "<title>" .. tostring(htmlEscape(title)) .. "</title>" .. tostring(OFFICE_CSS) .. "</head><body>" .. tostring(body_html) .. "</body></html>"
end
return {
  OFFICE_CSS = OFFICE_CSS,
  htmlizeOffice = htmlizeOffice,
  buildOfficeHtmlDocument = buildOfficeHtmlDocument
}
