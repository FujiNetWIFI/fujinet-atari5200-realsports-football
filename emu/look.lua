-- look.lua -- drive the stock game on a timetable; log $F0 changes and take
-- snapshots.
--   PRESS  "frame:act+act;frame:-act;..."  acts: k<key> (k1, k*, kstart...),
--          f1/f2 (fire), t1/t2 (top), s1=x,y / s2=x,y (hex stick), s1 / s2
--          centre. A leading '-' releases a key/button.
--   SNAPS  "frame,frame,..."   END frame to exit (default 3000)
local A = dofile(os.getenv("RSF_EMU") .. "/a52.lua")
local steps = {}
for f, acts in (os.getenv("PRESS") or ""):gmatch("(%d+):([^;]+)") do
  steps[#steps + 1] = { f = tonumber(f), acts = acts }
end
local snaps = {}
for f in (os.getenv("SNAPS") or ""):gmatch("%d+") do snaps[tonumber(f)] = true end
local stop = tonumber(os.getenv("END") or "3000")
local n, lastf0 = 0, -1

local function act(a)
  local rel = a:sub(1, 1) == "-"
  if rel then a = a:sub(2) end
  local k = a:match("^k(.+)$")
  if k then A.key(k, not rel); return end
  local p = a:match("^f(%d)$")
  if p then A.fire(tonumber(p), not rel); return end
  p = a:match("^t(%d)$")
  if p then A.top(tonumber(p), not rel); return end
  local q, x, y = a:match("^s(%d)=(%x+),(%x+)$")
  if q then A.stick(tonumber(q), tonumber(x, 16), tonumber(y, 16)); return end
  q = a:match("^s(%d)$")
  if q then A.stick(tonumber(q)); return end
  error("look.lua: bad act " .. a)
end

A.every_frame(function()
  n = n + 1
  for _, s in ipairs(steps) do
    if s.f == n then for a in s.acts:gmatch("[^+]+") do act(a) end end
  end
  local f0 = A.rd(0xF0)
  if f0 ~= lastf0 then
    print(string.format("frame %5d  $F0=%02X  $03CA=%02X  $ED=%02X", n, f0, A.rd(0x3CA), A.rd(0xED)))
    lastf0 = f0
  end
  if snaps[n] then A.snap() end
  if n >= stop then A.exit() end
end)
