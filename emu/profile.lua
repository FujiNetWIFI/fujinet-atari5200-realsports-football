-- profile.lua -- M0: what the stock game touches, from where, and in which
-- context; how long a main pass takes. Starts a two-player game (SHORT GAME
-- unless PROF_REG=1) and fuzzes both sticks, both buttons and the keypad.
-- Output (stdout), one record per line:
--   W addr ctx:pc*n ...   RAM writes ($0000-$3FFF); ctx M main, N NMI (VBI or
--                         DLI), I IRQ (keypad/top button), B BIOS-only code
--   R addr ctx:pc*n ...   reads of the cells listed in WATCH_R
--   HW addr ctx:pc*n ...  reads of $C010-$C013, $D40B, $E80A (+ any $E8xx)
--   PASS f0 len n         main passes by $F0 and length in frames
--   SPLOW sp ctx:pc       lowest stack byte written
--   F0 frame value        $F0 timeline
--   ENTRY $08-$10 ...     colour shadows when the game's entry $6000 runs
local A = dofile(os.getenv("RSF_EMU") .. "/a52.lua")
local secs = tonumber(os.getenv("PROF_SECS") or "300")
local reg = os.getenv("PROF_REG") == "1"
local seed = tonumber(os.getenv("PROF_SEED") or "4660")
local cpu, prog = A.cpu, A.prog
local W, R, HW, PASS = {}, {}, {}, {}
local ctxstack = {}   -- saved SP of each interrupt we are inside
local ctxkind = {}
local splow, splow_who = 0x1FF, ""
local nframe, lastf0 = 0, -1
local pass_start, pass_f0 = nil, 0

local function sp() return cpu.state["SP"].value & 0xFF end
local function ctx()
  local s = sp()
  while #ctxstack > 0 and s >= ctxstack[#ctxstack] do
    ctxstack[#ctxstack] = nil; ctxkind[#ctxkind] = nil
  end
  if #ctxkind == 0 then return "M" end
  return ctxkind[#ctxkind]
end
local function who()
  -- the PC in a tap is past the operand; good enough to name the instruction
  return string.format("%s:%04X", ctx(), cpu.state["PC"].value)
end
local function bump(t, a, k)
  local e = t[a]
  if not e then e = {}; t[a] = e end
  e[k] = (e[k] or 0) + 1
end

-- Interrupt entry = the vector fetch. The 6502 has pushed PC and P (SP-3).
_G.__pv = prog:install_read_tap(0xFFFA, 0xFFFF, "vec", function(off)
  if off == 0xFFFA then
    ctx(); ctxstack[#ctxstack + 1] = sp() + 3; ctxkind[#ctxkind + 1] = "N"
  elseif off == 0xFFFE then
    ctx(); ctxstack[#ctxstack + 1] = sp() + 3; ctxkind[#ctxkind + 1] = "I"
  end
end)

_G.__pw = prog:install_write_tap(0x0000, 0x3FFF, "pw", function(off, data)
  local k = who()
  bump(W, off, k)
  if off >= 0x100 and off <= 0x1FF and off < splow then splow, splow_who = off, k end
end)

local WATCH_R = { 0x01, 0x02, 0x04, 0x1A, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18,
  0x3FC, 0x3FD, 0x3FB, 0x3AE, 0x3AF, 0x3B0, 0x3B1, 0x3B2, 0x3B3, 0x3B4, 0x3B5, 0x3AD, 0x3A8,
  0x3F7, 0x3F8, 0x3F3, 0x3F4, 0xE9, 0xEA, 0x417, 0x418, 0x419, 0x41A, 0x41B, 0x41C, 0x41D,
  0x41E, 0x41F, 0x420, 0x421, 0x422, 0x2AF, 0x3B8, 0xED, 0x2B0, 0x413, 0x450, 0x451, 0x452,
  0x453, 0x454, 0x3CA, 0xDF, 0xE0, 0xE7 }
_G.__pr = {}
for i, a in ipairs(WATCH_R) do
  _G.__pr[i] = prog:install_read_tap(a, a, "r" .. a, function(off) bump(R, off, who()) end)
end
_G.__hw1 = prog:install_read_tap(0xC010, 0xC013, "trig", function(off) bump(HW, off, who()) end)
_G.__hw2 = prog:install_read_tap(0xD40B, 0xD40B, "vc", function(off) bump(HW, off, who()) end)
_G.__hw3 = prog:install_read_tap(0xE800, 0xE8FF, "pokey", function(off) bump(HW, off, who()) end)

-- Main pass boundary: the game's `sta $03AD` of 3 at $6466 (main context).
_G.__pass = prog:install_write_tap(0x03AD, 0x03AD, "pass", function(off, data)
  if data == 3 and ctx() == "M" then
    local f = A.frame()
    if pass_start then
      local len = f - pass_start
      bump(PASS, pass_f0, len)
    end
    pass_start, pass_f0 = f, A.rd(0xF0)
  end
end)

-- Entry state
_G.__entry = prog:install_read_tap(0x6000, 0x6000, "entry", function(off)
  if cpu.state["PC"].value == 0x6000 or cpu.state["PC"].value == 0x6001 then
    local s = {}
    for a = 0x08, 0x10 do s[#s + 1] = string.format("%02X", A.rd(a)) end
    print("ENTRY $08-$10 " .. table.concat(s, " ") .. string.format(" SP=%02X", sp()))
  end
end)

-- Inputs
local r = A.rng(seed)
local keys = { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "#" }
local held = nil
local stop = secs * 60

A.every_frame(function()
  nframe = nframe + 1
  local f0 = A.rd(0xF0)
  if f0 ~= lastf0 then
    print(string.format("F0 %d %02X | %s | %s | %s", nframe, f0, A.text(0x43F, 40),
      A.text(0x467, 40), A.text(0x48F, 40)))
    lastf0 = f0
  end
  if nframe == 350 and not reg then A.key("#", true) end
  if nframe == 360 and not reg then A.key("#", false) end
  if nframe == 400 then A.key("start", true) end
  if nframe == 410 then A.key("start", false) end
  if nframe > 500 then
    if held and nframe >= held.until_f then A.key(held.k, false); held = nil end
    if not held and r(30) == 0 then
      held = { k = keys[r(#keys) + 1], until_f = nframe + 4 + r(6) }
      A.key(held.k, true)
    end
    for p = 1, 2 do
      if r(20) == 0 then A.stick(p, r(0xE5), r(0xE5)) end
      if r(40) == 0 then A.stick(p) end
      if r(15) == 0 then A.fire(p, r(2) == 0) end
      if r(60) == 0 then A.top(p, r(3) == 0) end
    end
  end
  if nframe >= stop then
    local function dump(tag, t)
      local addrs = {}
      for a in pairs(t) do addrs[#addrs + 1] = a end
      table.sort(addrs)
      for _, a in ipairs(addrs) do
        local ks = {}
        for k, n in pairs(t[a]) do ks[#ks + 1] = { k, n } end
        table.sort(ks, function(x, y) return x[1] < y[1] end)
        local s = {}
        for _, kn in ipairs(ks) do s[#s + 1] = kn[1] .. "*" .. kn[2] end
        print(string.format("%s %04X %s", tag, a, table.concat(s, " ")))
      end
    end
    dump("W", W); dump("R", R); dump("HW", HW)
    for f0, t in pairs(PASS) do
      for len, n in pairs(t) do print(string.format("PASS %02X %d %d", f0, len, n)) end
    end
    print(string.format("SPLOW %02X %s", splow & 0xFF, splow_who))
    A.exit()
  end
end)
