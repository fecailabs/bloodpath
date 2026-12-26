local here = (arg and arg[0] or ""):match("(.*/)") or "./"
package.path = here .. "../lib/?.lua;" .. package.path
local queries = require("queries")
local render = require("render")
local cli = require("cli")

local function decodeJson(text)
  local pos = 1
  local function skip()
    while pos <= #text and text:sub(pos, pos):match("[ \t\r\n]") do
      pos = pos + 1
    end
  end
  local parseValue
  local function parseString()
    assert(text:sub(pos, pos) == '"', "expected string start at offset " .. pos)
    pos = pos + 1
    local out = {}
    while true do
      local ch = text:sub(pos, pos)
      pos = pos + 1
      if ch == '"' then
        break
      elseif ch == "\\" then
        local esc = text:sub(pos, pos)
        pos = pos + 1
        local map = {['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t"}
        assert(map[esc], "unsupported escape: " .. esc)
        out[#out + 1] = map[esc]
      else
        assert(ch ~= "", "unterminated string")
        out[#out + 1] = ch
      end
    end
    return table.concat(out)
  end
  parseValue = function()
    skip()
    local ch = text:sub(pos, pos)
    if ch == "{" then
      pos = pos + 1
      local obj = {}
      skip()
      if text:sub(pos, pos) == "}" then
        pos = pos + 1
        return obj
      end
      while true do
        skip()
        local key = parseString()
        skip()
        assert(text:sub(pos, pos) == ":", "expected colon at offset " .. pos)
        pos = pos + 1
        obj[key] = parseValue()
        skip()
        local sep = text:sub(pos, pos)
        pos = pos + 1
        if sep == "}" then
          return obj
        end
        assert(sep == ",", "expected comma at offset " .. pos - 1)
      end
    elseif ch == "[" then
      pos = pos + 1
      local arr = {}
      skip()
      if text:sub(pos, pos) == "]" then
        pos = pos + 1
        return arr
      end
      while true do
        arr[#arr + 1] = parseValue()
        skip()
        local sep = text:sub(pos, pos)
        pos = pos + 1
        if sep == "]" then
          return arr
        end
        assert(sep == ",", "expected comma at offset " .. pos - 1)
      end
    elseif ch == '"' then
      return parseString()
    elseif text:sub(pos, pos + 3) == "true" then
      pos = pos + 4
      return true
    elseif text:sub(pos, pos + 4) == "false" then
      pos = pos + 5
      return false
    elseif text:sub(pos, pos + 3) == "null" then
      pos = pos + 4
      return nil
    else
      local number = text:match("^-?%d+%.?%d*", pos)
      assert(number, "expected number at offset " .. pos)
      pos = pos + #number
      return tonumber(number)
    end
  end
  local value = parseValue()
  skip()
  assert(pos == #text + 1, "trailing content after json value at offset " .. pos)
  return value
end

local demo = {name = "demo", category = "acl", description = "demo entry", cypher = "MATCH (a) WITH a RETURN a"}
local demoJson = cli.exportJson({demo})
local demoExpected = '{"queries":[{"category":"acl","cypher":"MATCH (a) WITH a RETURN a","description":"demo entry","name":"demo","placeholders":[]}],"tool":"bloodpath","version":"0.1.0"}'
assert(demoJson == demoExpected, "single entry fixture must encode to the exact expected string")

local registryJson = cli.exportJson(queries.list())
local decoded = decodeJson(registryJson)
assert(decoded.tool == "bloodpath", "export must carry the tool name")
assert(decoded.version == "0.1.0", "export must carry the version")
assert(#decoded.queries == queries.count(), "export must contain every query")
local byName = {}
for i, item in ipairs(decoded.queries) do
  byName[item.name] = item
  assert(item.category and item.description and item.cypher, "exported entry must carry all fields: " .. item.name)
  local expectedPlaceholders = table.concat(render.placeholders(queries.get(item.name)), ",")
  assert(table.concat(item.placeholders, ",") == expectedPlaceholders, "exported placeholders must match the registry: " .. item.name)
end
for i, name in ipairs(queries.names()) do
  assert(byName[name], "decoded export must contain " .. name)
end

local tmp = os.tmpname()
assert(cli.run({"export", "-o", tmp, "--json"}) == 0, "export --json must exit 0")
local file = io.open(tmp, "r")
local fileContent = file:read("*a")
file:close()
assert(fileContent == registryJson, "exported json file must equal the in memory export")
assert(decodeJson(fileContent).tool == "bloodpath", "exported json file must decode")

local textPath = tmp .. ".txt"
assert(cli.run({"export", "-o", textPath}) == 0, "text export must exit 0")
local textFile = io.open(textPath, "r")
local textContent = textFile:read("*a")
textFile:close()
local lines = {}
for line in textContent:gmatch("[^\n]+") do
  lines[#lines + 1] = line
  local fields = {}
  for field in line:gmatch("[^\t]+") do
    fields[#fields + 1] = field
  end
  assert(#fields == 3, "text export line must have three fields")
  assert(queries.get(fields[1]), "text export line must reference a registry query")
end
assert(#lines == queries.count(), "text export must have one line per query")

local capturedOut, capturedCode = (function()
  local tmpOut = os.tmpname()
  local handle = io.open(tmpOut, "w")
  local previous = io.output()
  io.output(handle)
  local code = cli.run({"export", "-o", "-", "--json"})
  io.output(previous)
  handle:close()
  local reader = io.open(tmpOut, "r")
  local data = reader:read("*a")
  reader:close()
  os.remove(tmpOut)
  return data, code
end)()
assert(capturedCode == 0, "export to stdout must exit 0")
assert(capturedOut == registryJson, "export to stdout must print the json document")

os.remove(tmp)
os.remove(textPath)

io.write("exporttest: ok\n")
