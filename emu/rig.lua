-- rig.lua -- one console of the two-player rig. Prints the STAT block every
-- STAT_EVERY seconds and once more as FINAL, and every SIM_EVERY ticks a
-- hash of the sim state taken as the gate feeds that tick ("SIM tick
-- hash"): the two consoles' lists must agree tick for tick.
--   RIG_SECS     run length (emulated seconds)
--   M4_AT        if set: this many seconds into the match, poke M4_ADDR :=
--                M4_VAL (a desync, for make m4)
--   SHOT_TICKS   if set: a snapshot named shotNNNNN.png when the gate feeds
--                each of these ticks (comma list), for the README
--   SCREEN_TEXT  1 = print our own mode-2 screen as text at the end
local A = dofile(os.getenv("RSF_EMU") .. "/a52.lua")
local STAT = 0x0560
local secs = tonumber(os.getenv("RIG_SECS") or "90")
local every = tonumber(os.getenv("STAT_EVERY") or "10")
local sim_every = tonumber(os.getenv("SIM_EVERY") or "128")
local m4_at = tonumber(os.getenv("M4_AT") or "-1")
local m4_addr = tonumber(os.getenv("M4_ADDR") or "0x03ED")
local m4_val = tonumber(os.getenv("M4_VAL") or "0x77")
local text = os.getenv("SCREEN_TEXT") == "1"
local shots = {}
for t in (os.getenv("SHOT_TICKS") or ""):gmatch("%d+") do shots[tonumber(t)] = true end
local NAMES = { "ACTIVE", "ROLE", "DROPPED", "WHY", "PSCR", "TLO", "THI", "SLIP",
  "REJ", "TMO", "ERR", "HOLD", "PEND", "LEAD", "STL", "RSY", "HLD", "GATE",
  "WAITED", "DELAY", "WMLO", "WMHI", "CRCLO", "CRCHI", "MIS", "MODE", "SES",
  "POLL" }
-- the CRC's regions (src/netcode/image.inc)
local REGIONS = { { 0x19, 1 }, { 0x1B, 1 }, { 0x1D, 0x20 }, { 0x4D, 0x92 },
  { 0xE8, 0x16 }, { 0x0220, 0x188 }, { 0x03A9, 4 }, { 0x03B6, 0x45 }, { 0x03FE, 0x157 } }
local shot_ses = os.getenv("SHOT_SES") == "1"
local msgs = {}
local ses_last, ses_at = -1, 0
local frame, started, poked = 0, nil, false
local spmin = 0xFF

_G.__sp = A.prog:install_write_tap(0x0100, 0x01FF, "rsp", function(off)
  local a = off & 0xFF
  if a < spmin then spmin = a end
end)

local function simhash()
  local h = 2166136261
  for _, r in ipairs(REGIONS) do
    for a = r[1], r[1] + r[2] - 1 do
      h = ((h ~ A.rd(a)) * 16777619) & 0xFFFFFFFF
    end
  end
  return h
end

-- the gate writes FED_LO then FED_HI once it has fed a tick
_G.__fed = A.prog:install_write_tap(STAT + 0x22, STAT + 0x22, "fed", function(off, data)
  local tick = A.rd(STAT + 0x21) | (data << 8)
  if A.rd(STAT + 0x19) == 1 and sim_every > 0 and tick % sim_every == 0 then
    print(string.format("SIM %d %08X", tick, simhash()))
  end
  if shots[tick] then
    shots[tick] = nil
    manager.machine.screens[":screen"]:snapshot(string.format("shot%05d.png", tick))
  end
end)

local function stat(tag)
  local t = {}
  for i, n in ipairs(NAMES) do
    t[#t + 1] = string.format("%s=%02X", n, A.rd(STAT + i - 1))
  end
  local tick = A.rd(STAT + 5) + 256 * A.rd(STAT + 6)
  print(string.format("%s t=%.1f tick=%d %s SPMIN=%02X F0=%02X OPT=%02X | %s | %s | %s", tag,
    A.now(), tick, table.concat(t, " "), spmin, A.rd(0xF0), A.rd(0x3CA), A.text(0x43F, 40),
    A.text(0x467, 40), A.text(0x48F, 40)))
end

local function screen()
  for r = 0, 23 do
    local s = A.text(0x1000 + r * 40, 40)
    if #s > 0 then print(string.format("SCR %2d %s", r, s)) end
  end
end

A.every_frame(function()
  frame = frame + 1
  if shot_ses then
    -- the session's screens, a beat after each appears (README shots)
    local ses = A.rd(STAT + 0x1A)
    if ses ~= ses_last then ses_last, ses_at = ses, frame end
    if (ses == 3 and frame - ses_at == 150) or (ses == 4 and frame - ses_at == 40) then
      manager.machine.screens[":screen"]:snapshot(string.format("session%d.png", ses))
    end
  end
  if not started and A.rd(STAT + 0x19) == 1 and A.rd(STAT + 0x1A) == 5 then
    started = frame
    print(string.format("MATCH t=%.1f role=%d", A.now(), A.rd(STAT + 1)))
  end
  if started and m4_at >= 0 and not poked and frame - started >= m4_at * 60 then
    poked = true
    A.wr(m4_addr, m4_val)
    print(string.format("POKE $%04X := $%02X at tick %d", m4_addr, m4_val,
      A.rd(STAT + 5) + 256 * A.rd(STAT + 6)))
  end
  if started and frame % 30 == 0 then
    local m = A.text(0x48F, 40):gsub("^%s+", "")
    if #m > 0 and not m:find("PICK") and not m:find("CHANGE") and not msgs[m] then
      msgs[m] = true
      print(string.format("MSG tick %d %s | %s", A.rd(STAT + 5) + 256 * A.rd(STAT + 6), m,
        A.text(0x43F, 40)))
    end
  end
  if every > 0 and frame % (every * 60) == 0 then stat("STAT") end
  if frame >= secs * 60 then
    A.snap()
    stat("FINAL")
    if text then screen() end
    A.exit()
  end
end)
