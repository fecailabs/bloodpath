local validate = {}

local function stripQuoted(text)
  local out = {}
  local i = 1
  local openQuote = nil
  while i <= #text do
    local ch = text:sub(i, i)
    if openQuote then
      if ch == "\\" then
        i = i + 1
      elseif ch == openQuote then
        openQuote = nil
      end
      out[i] = " "
    elseif ch == "'" or ch == '"' then
      openQuote = ch
      out[i] = " "
    else
      out[i] = ch
    end
    i = i + 1
  end
  return table.concat(out), openQuote
end

local function checkPlaceholders(text, problems)
  local pos = 1
  while true do
    local open = text:find("{{", pos, true)
    local stray = text:find("}}", pos, true)
    if stray and (not open or stray < open) then
      problems[#problems + 1] = "stray placeholder close at offset " .. stray
      pos = stray + 2
    elseif open then
      local close = text:find("}}", open + 2, true)
      if not close then
        problems[#problems + 1] = "placeholder {{ at offset " .. open .. " is never closed"
        break
      end
      local name = text:sub(open + 2, close - 1)
      if not name:match("^%u+$") then
        problems[#problems + 1] = "placeholder name '" .. name .. "' must be uppercase letters only"
      end
      pos = close + 2
    else
      break
    end
  end
end

local closerFor = { ["("] = ")", ["["] = "]", ["{"] = "}" }

local function checkBrackets(stripped, problems)
  local stack = {}
  for i = 1, #stripped do
    local ch = stripped:sub(i, i)
    if closerFor[ch] then
      stack[#stack + 1] = {ch = ch, offset = i}
    elseif ch == ")" or ch == "]" or ch == "}" then
      local top = stack[#stack]
      if not top then
        problems[#problems + 1] = "unexpected " .. ch .. " at offset " .. i
      elseif closerFor[top.ch] ~= ch then
        problems[#problems + 1] = "bracket mismatch: " .. top.ch .. " opened at offset " .. top.offset .. " but " .. ch .. " found at offset " .. i
        table.remove(stack)
      else
        table.remove(stack)
      end
    end
  end
  for j = #stack, 1, -1 do
    problems[#problems + 1] = "unclosed " .. stack[j].ch .. " at offset " .. stack[j].offset
  end
end

local function checkKeywords(stripped, problems)
  local hasMatchOrCall = false
  local hasWith = false
  local hasReturn = false
  local prev = nil
  for word in stripped:gmatch("%a+") do
    local upper = string.upper(word)
    if upper == "MATCH" or upper == "CALL" then
      hasMatchOrCall = true
    elseif upper == "RETURN" then
      hasReturn = true
    elseif upper == "WITH" and prev ~= "STARTS" and prev ~= "ENDS" then
      hasWith = true
    end
    prev = upper
  end
  if not hasMatchOrCall then
    problems[#problems + 1] = "query has neither MATCH nor CALL"
  end
  if not hasWith then
    problems[#problems + 1] = "query has no WITH clause"
  end
  if not hasReturn then
    problems[#problems + 1] = "query has no RETURN clause"
  end
end

function validate.checkEntry(entry)
  local problems = {}
  local text = entry.cypher or ""
  if type(text) ~= "string" or #text == 0 then
    return {"query has no cypher text"}
  end
  checkPlaceholders(text, problems)
  local stripped, openQuote = stripQuoted(text)
  if openQuote == "'" then
    problems[#problems + 1] = "unterminated single quoted string"
  elseif openQuote == '"' then
    problems[#problems + 1] = "unterminated double quoted string"
  end
  checkBrackets(stripped, problems)
  checkKeywords(stripped, problems)
  return problems
end

function validate.checkRegistry(entries)
  local report = {}
  local bad = 0
  for i, entry in ipairs(entries) do
    local problems = validate.checkEntry(entry)
    for j, problem in ipairs(problems) do
      report[#report + 1] = entry.name .. ": " .. problem
      bad = bad + 1
    end
  end
  return bad == 0, report
end

return validate
