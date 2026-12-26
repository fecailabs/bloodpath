local render = {}

local function plainReplace(text, from, to)
  local pattern = from:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
  return (text:gsub(pattern, function()
    return to
  end))
end

function render.placeholders(entry)
  local seen = {}
  local out = {}
  for name in entry.cypher:gmatch("{{(%u+)}}") do
    if not seen[name] then
      seen[name] = true
      out[#out + 1] = name
    end
  end
  table.sort(out)
  return out
end

function render.declares(entry, placeholder)
  for i, name in ipairs(render.placeholders(entry)) do
    if name == placeholder then
      return true
    end
  end
  return false
end

function render.render(entry, values)
  values = values or {}
  local text = entry.cypher
  local placeholders = render.placeholders(entry)
  for i, name in ipairs(placeholders) do
    local key = string.lower(name)
    if values[key] == nil or values[key] == "" then
      return nil, "missing value for placeholder " .. name .. " required by query " .. entry.name
    end
  end
  if values.user ~= nil and values.user ~= "" and not render.declares(entry, "USER") then
    return nil, "query " .. entry.name .. " does not declare a " .. "{{USER}}" .. " placeholder"
  end
  for i, name in ipairs(placeholders) do
    text = plainReplace(text, "{{" .. name .. "}}", values[string.lower(name)])
  end
  return text
end

function render.highlight(text, enabled)
  if not enabled then
    return text
  end
  return (text:gsub("{{%u+}}", "\27[7m%0\27[0m"))
end

return render
