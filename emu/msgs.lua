-- msgs.lua -- run until GAME OVER (or END frames), logging every $F0 state
-- and every message the game puts on its third text row.
local A = dofile(os.getenv("RSF_EMU") .. "/a52.lua")
local stop = tonumber(os.getenv("END") or "400000")
local n, seen, states = 0, {}, {}
local KEYS = { "TOUCHDOWN", "S A F E T Y", "TOUCHBACK", "FIELD GOAL", "HALFTIME", "GAME OVER", "QUARTER" }
A.every_frame(function()
  n = n + 1
  local f0 = string.format("%02X", A.rd(0xF0))
  if not states[f0] then states[f0] = true; print("STATE " .. f0 .. " frame " .. n) end
  local row = A.text(0x48F, 40) .. " " .. A.text(0x467, 40)
  for _, k in ipairs(KEYS) do
    local m = row:match(k .. "[^|]*")
    if m and not seen[k .. (k == "QUARTER" and row:match("QUARTER (%d)") or "")] then
      seen[k .. (k == "QUARTER" and row:match("QUARTER (%d)") or "")] = true
      print(string.format("MSG frame %d tick %d: %s | %s", n, A.rd(0x565) + 256 * A.rd(0x566), A.text(0x48F, 40), A.text(0x43F, 40)))
    end
  end
  if seen["GAME OVER"] and not seen.__done then seen.__done = n end
  if (seen.__done and n - seen.__done > 300) or n >= stop then
    print(string.format("END frame %d | %s | %s", n, A.text(0x43F, 40), A.text(0x467, 40)))
    A.snap(); A.exit()
  end
end)
