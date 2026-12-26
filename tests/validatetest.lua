local here = (arg and arg[0] or ""):match("(.*/)") or "./"
package.path = here .. "../lib/?.lua;" .. package.path
local queries = require("queries")
local validate = require("validate")

for i, entry in ipairs(queries.list()) do
  local problems = validate.checkEntry(entry)
  assert(#problems == 0, "shipped query must pass offline validation (" .. entry.name .. "): " .. table.concat(problems, "; "))
end

local okAll, report = validate.checkRegistry(queries.list())
assert(okAll, "checkRegistry must report the shipped registry as clean")
assert(#report == 0, "clean registry must produce an empty report")

local function clone(entry, cypher)
  return {name = entry.name, category = entry.category, description = entry.description, cypher = cypher}
end

local base = queries.get("spn-accounts")

local parenBroken = clone(base, base.cypher .. ")")
local parenProblems = validate.checkEntry(parenBroken)
assert(#parenProblems >= 1, "unbalanced closing paren must be caught")
local parenMessage = table.concat(parenProblems, "; ")
assert(parenMessage:find("unexpected %)"), "paren problem message must mention the offending paren")

local parenOpen = clone(base, base.cypher .. "MATCH (extra")
local openProblems = validate.checkEntry(parenOpen)
assert(#openProblems >= 1, "unclosed paren must be caught")
assert(table.concat(openProblems, "; "):find("unclosed %("), "unclosed paren message must name the bracket")

local quoteBroken = clone(base, base.cypher .. " WHERE x = 'oops")
local quoteProblems = validate.checkEntry(quoteBroken)
assert(#quoteProblems >= 1, "unterminated quote must be caught")
assert(table.concat(quoteProblems, "; "):find("unterminated single quoted string"), "single quote problem must be reported")

local quoteInQuote = clone(base, [[MATCH (a {p: "o'brien"}) WITH a RETURN a]])
assert(#validate.checkEntry(quoteInQuote) == 0, "a single quote inside double quotes must not break string tracking")

local unclosedToken = clone(base, base.cypher:gsub("{{DOMAIN}}", "{{DOMAIN", 1))
local placeholderProblems = validate.checkEntry(unclosedToken)
assert(#placeholderProblems >= 1, "unclosed placeholder must be caught")
assert(table.concat(placeholderProblems, "; "):find("never closed"), "unclosed placeholder message must say never closed")

local lowercaseToken = clone(base, base.cypher:gsub("{{DOMAIN}}", "{{domain}}", 1))
local lowercaseProblems = validate.checkEntry(lowercaseToken)
assert(#lowercaseProblems >= 1, "lowercase placeholder name must be caught")
assert(table.concat(lowercaseProblems, "; "):find("uppercase"), "lowercase placeholder message must mention uppercase")

local strayCloser = clone(base, base.cypher .. "}}")
local strayProblems = validate.checkEntry(strayCloser)
assert(#strayProblems >= 1, "stray placeholder close must be caught")
assert(table.concat(strayProblems, "; "):find("stray placeholder close"), "stray close message must be precise")

local noReturn = {name = "synthetic", category = "acl", description = "d", cypher = "MATCH (a) WITH a"}
local noReturnProblems = validate.checkEntry(noReturn)
assert(#noReturnProblems >= 1, "missing RETURN must be caught")
assert(table.concat(noReturnProblems, "; "):find("no RETURN clause"), "missing RETURN message must be explicit")

local noMatch = {name = "synthetic", category = "acl", description = "d", cypher = "WITH 1 AS x RETURN x"}
local noMatchProblems = validate.checkEntry(noMatch)
assert(#noMatchProblems >= 1, "missing MATCH and CALL must be caught")
assert(table.concat(noMatchProblems, "; "):find("neither MATCH nor CALL"), "missing MATCH message must be explicit")

local noWith = {name = "synthetic", category = "acl", description = "d", cypher = "MATCH (a) RETURN a"}
local noWithProblems = validate.checkEntry(noWith)
assert(#noWithProblems >= 1, "missing WITH must be caught")
assert(table.concat(noWithProblems, "; "):find("no WITH clause"), "missing WITH message must be explicit")

local startsWithOnly = {name = "synthetic", category = "acl", description = "d", cypher = "MATCH (a) WHERE a.name STARTS WITH 'x' RETURN a"}
local startsProblems = validate.checkEntry(startsWithOnly)
local startsMessage = table.concat(startsProblems, "; ")
assert(startsMessage:find("no WITH clause"), "STARTS WITH must not satisfy the WITH clause rule")

local callQuery = {name = "synthetic", category = "inventory", description = "d", cypher = "CALL db.labels() YIELD label WITH label RETURN label"}
assert(#validate.checkEntry(callQuery) == 0, "CALL must satisfy the source clause rule")

local lowerKeywords = {name = "synthetic", category = "inventory", description = "d", cypher = "match (a) with a return a"}
assert(#validate.checkEntry(lowerKeywords) == 0, "keyword checks must be case insensitive")

local emptyEntry = {name = "broken", category = "acl", description = "d"}
assert(#validate.checkEntry(emptyEntry) == 1, "entry without cypher must report exactly one problem")

io.write("validatetest: ok\n")
