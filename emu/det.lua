-- det.lua -- the determinism gate's recorder. TRACE builds write each tick's
-- whole-state checksum into STAT (TRACE_LO/HI, then its tick, high byte
-- last); this logs one line per tick, "T tick crc", and at DET_TICKS the
-- state the run ended in (a run that never left the options screen agrees
-- with anything: look where it ended up -- Tecmo Bowl trap 2).
local A = dofile(os.getenv("RSF_EMU") .. "/a52.lua")
local STAT = 0x0560
local want = tonumber(os.getenv("DET_TICKS") or "12000")
local n, states, seen = 0, {}, {}
local last_f0 = -1

_G.__dt = A.prog:install_write_tap(STAT + 0x1F, STAT + 0x1F, "trace", function(off, data)
  local tick = A.rd(STAT + 0x1E) | (data << 8)
  local crc = A.rd(STAT + 0x1C) | (A.rd(STAT + 0x1D) << 8)
  print(string.format("T %d %04X", tick, crc))
  n = n + 1
end)

A.every_frame(function()
  local f0 = A.rd(0xF0)
  if f0 ~= last_f0 then
    last_f0 = f0
    if not seen[f0] then seen[f0] = true; states[#states + 1] = string.format("%02X", f0) end
  end
  if n > want then
    print("END F0=" .. string.format("%02X", f0) .. " states " .. table.concat(states, ","))
    print("END | " .. A.text(0x43F, 40) .. " | " .. A.text(0x467, 40) .. " | " .. A.text(0x48F, 40))
    A.snap()
    A.exit()
  end
end)
