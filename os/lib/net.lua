-- net: internet card helpers. Waiting calls yield, so other services run meanwhile.
local net = {}

local function card() return assert(dev("internet"), "no internet card") end

net.timeout = 10 -- seconds; a server that does not answer must not stop the service for ever

-- Waits for the next internet event, or closes h and raises "timeout" after the deadline.
local function wait(h, deadline)
  if computer.uptime() > deadline then
    h.close()
    error("timeout", 0)
  end
  pull(0.1, "internet_ready")
end

-- Waits until the connection is open. finishConnect gives false while it waits (for HTTP, until
-- the response headers come) and nil, reason when it failed (refused, or an HTTP error status).
local function opened(h, deadline)
  while true do
    local ok, err = h.finishConnect()
    if ok then return h end
    if err then
      h.close()
      error(err, 0)
    end
    wait(h, deadline)
  end
end

-- HTTP request; body nil means GET. Returns status code, body, headers.
function net.request(url, body, headers, method)
  local deadline = computer.uptime() + net.timeout
  local h = opened(assert(card().request(url, body, headers, method)), deadline)
  local code, _, hdrs = h.response()
  while not code do
    wait(h, deadline)
    code, _, hdrs = h.response()
  end
  local buf = {}
  while true do
    local chunk, err = h.read()
    if chunk == nil then
      h.close()
      if err then error(err) end
      return code, table.concat(buf), hdrs
    end
    if chunk == "" then wait(h, deadline) else buf[#buf + 1] = chunk end
  end
end

-- Open TCP socket handle (read, write, close).
function net.connect(host, port)
  return opened(assert(card().connect(host, port)), computer.uptime() + net.timeout)
end

-- Next data from a TCP socket; waits until some comes. nil when the peer closed.
function net.read(h)
  while true do
    local chunk = h.read()
    if chunk ~= "" then return chunk end
    pull(1, "internet_ready")
  end
end

local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

-- JSON text of v. A table with a [1] is an array, any other table an object.
function net.json(v)
  local t = type(v)
  if t == "table" then
    local out = {}
    if v[1] ~= nil then
      for i = 1, #v do out[i] = net.json(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    for k, x in pairs(v) do out[#out + 1] = net.json(tostring(k)) .. ":" .. net.json(x) end
    return "{" .. table.concat(out, ",") .. "}"
  elseif t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c) return ESC[c] or ("\\u%04x"):format(c:byte()) end) .. '"'
  elseif t == "boolean" or (t == "number" and v == v and v ~= math.huge and v ~= -math.huge) then
    return tostring(v)
  end
  return "null"
end

return net
