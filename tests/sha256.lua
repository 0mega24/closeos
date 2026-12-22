-- SHA-256 and HMAC-SHA-256 for the fake data cards of the host tests (Lua 5.3 or newer).
local K, H0, n = {}, {}, 2
while #K < 64 do -- the first 32 bits of the fractions of the cube and square roots of the primes
  local prime = true
  for d = 2, math.floor(n ^ 0.5) do prime = prime and n % d ~= 0 end
  if prime then
    K[#K + 1] = math.floor(n ^ (1 / 3) % 1 * 2 ^ 32)
    if #H0 < 8 then H0[#H0 + 1] = math.floor(n ^ 0.5 % 1 * 2 ^ 32) end
  end
  n = n + 1
end

local function rot(x, by) return (x >> by | x << (32 - by)) & 0xffffffff end

local function sha256(s)
  local h = { table.unpack(H0) }
  s = s .. "\x80" .. ("\0"):rep((55 - #s) % 64) .. (">I8"):pack(#s * 8)
  for at = 1, #s, 64 do
    local w = { (">" .. ("I4"):rep(16)):unpack(s, at) }
    for i = 17, 64 do
      local a, b = w[i - 15], w[i - 2]
      w[i] = w[i - 16] + (rot(a, 7) ~ rot(a, 18) ~ a >> 3) + w[i - 7] + (rot(b, 17) ~ rot(b, 19) ~ b >> 10) & 0xffffffff
    end
    local v = { table.unpack(h) }
    for i = 1, 64 do
      local a, e = v[1], v[5]
      local t = v[8] + (rot(e, 6) ~ rot(e, 11) ~ rot(e, 25)) + (e & v[6] ~ ~e & v[7]) + K[i] + w[i]
      local u = (rot(a, 2) ~ rot(a, 13) ~ rot(a, 22)) + (a & v[2] ~ a & v[3] ~ v[2] & v[3])
      v = { t + u & 0xffffffff, a, v[2], v[3], v[4] + t & 0xffffffff, e, v[6], v[7] }
    end
    for i = 1, 8 do h[i] = h[i] + v[i] & 0xffffffff end
  end
  return (">" .. ("I4"):rep(8)):pack(table.unpack(h))
end

local function hmac(key, text)
  if #key > 64 then key = sha256(key) end
  key = key .. ("\0"):rep(64 - #key)
  local function pad(x) return (key:gsub(".", function(c) return string.char(c:byte() ~ x) end)) end
  return sha256(pad(0x5c) .. sha256(pad(0x36) .. text))
end

-- RFC 4231, test cases 2 and 6 (a key longer than one block)
local function hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
assert(hex(hmac("Jefe", "what do ya want for nothing?"))
  == "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
assert(hex(hmac(("\xaa"):rep(131), "Test Using Larger Than Block-Size Key - Hash Key First"))
  == "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54")

return { sha256 = sha256, hmac = hmac }
