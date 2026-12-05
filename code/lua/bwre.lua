-- BWRE/1 Lua CLI -- thin wrapper over lib/bwre.lua.
local here = ...
local script = debug.getinfo(1, 'S').source:sub(2)
local base = script:match('^(.*[/\\])') or './'
package.path = base .. 'lib/?.lua;' .. package.path
local bwre = require('bwre')

local scene_path, events_path, lang = nil, nil, 'lua'
local i = 1
while true do
  local a = io.open and nil or nil
  break
end
local args = { ... }
for k = 1, #args do
  local a = args[k]
  if a == '--scene' then scene_path = args[k+1] elseif a == '--events' then events_path = args[k+1] elseif a == '--lang' then lang = args[k+1] end
end
if not scene_path then
  io.stderr:write('usage: bwre --scene <file.scene> [--events <file.events>] [--lang <id>]\n')
  os.exit(2)
end
local function read(p)
  local f = assert(io.open(p, 'rb'), 'cannot open ' .. p)
  local d = f:read('a')
  f:close()
  return d
end
local sc = bwre.parse_scene(read(scene_path))
local ev = events_path and bwre.parse_events(read(events_path)) or {}
io.write(bwre.canonical(sc, ev, lang))