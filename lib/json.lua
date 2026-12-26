local json = {}

local shortEscapes = {
  ['"'] = '\\"',
  ['\\'] = '\\\\',
  ['\b'] = '\\b',
  ['\f'] = '\\f',
  ['\n'] = '\\n',
  ['\r'] = '\\r',
  ['\t'] = '\\t',
}

local function encodeString(value)
  local escaped = value:gsub('[%c"\\]', function(ch)
    local short = shortEscapes[ch]
    if short then
      return short
    end
    return string.format('\\u%04x', string.byte(ch))
  end)
  return '"' .. escaped .. '"'
end

local function encodeNumber(value)
  if value ~= value or value == math.huge or value == -math.huge then
    error("json: cannot encode non finite number")
  end
  if math.type(value) == "integer" then
    return string.format("%d", value)
  end
  return tostring(value)
end

local encode

local function encodeArray(value)
  local parts = {}
  for i = 1, #value do
    parts[i] = encode(value[i])
  end
  return "[" .. table.concat(parts, ",") .. "]"
end

local function encodeObject(value)
  local keys = {}
  for key in pairs(value) do
    if type(key) ~= "string" then
      error("json: object keys must be strings")
    end
    keys[#keys + 1] = key
  end
  table.sort(keys)
  local parts = {}
  for i, key in ipairs(keys) do
    local item = value[key]
    if item ~= nil then
      parts[#parts + 1] = encodeString(key) .. ":" .. encode(item)
    end
  end
  return "{" .. table.concat(parts, ",") .. "}"
end

function encode(value)
  local kind = type(value)
  if value == nil then
    return "null"
  elseif kind == "boolean" then
    return tostring(value)
  elseif kind == "number" then
    return encodeNumber(value)
  elseif kind == "string" then
    return encodeString(value)
  elseif kind == "table" then
    if #value > 0 or next(value) == nil then
      return encodeArray(value)
    end
    return encodeObject(value)
  end
  error("json: cannot encode value of type " .. kind)
end

json.encode = encode

return json
