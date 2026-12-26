local here = (arg and arg[0] or ""):match("(.*/)") or "./"
package.path = here .. "../lib/?.lua;" .. package.path
local queries = require("queries")
local render = require("render")

local spn = queries.get("spn-accounts")
local userQuery = queries.get("localadmin-reachability")

assert(#render.placeholders(spn) == 1 and render.placeholders(spn)[1] == "DOMAIN", "spn-accounts must declare only DOMAIN")
local userPlaceholders = render.placeholders(userQuery)
assert(#userPlaceholders == 2, "localadmin-reachability must declare two placeholders")
assert(userPlaceholders[1] == "DOMAIN" and userPlaceholders[2] == "USER", "placeholders must be sorted DOMAIN then USER")
assert(render.declares(userQuery, "USER"), "declares must find USER")
assert(not render.declares(spn, "USER"), "declares must reject undeclared USER")
assert(not render.declares(spn, "NOPE"), "declares must reject unknown placeholder")

local rendered = render.render(spn, {domain = "corp.local"})
local expected = spn.cypher:gsub("{{DOMAIN}}", "corp.local")
assert(rendered == expected, "render must substitute every {{DOMAIN}} occurrence exactly")
assert(not rendered:find("{{", 1, true), "rendered query must not contain leftover placeholder braces")
assert(rendered:find("corp.local", 1, true), "rendered query must contain the domain value")

local renderedUser = render.render(userQuery, {domain = "corp.local", user = "jane.doe"})
local expectedUser = userQuery.cypher:gsub("{{USER}}", "jane.doe"):gsub("{{DOMAIN}}", "corp.local")
assert(renderedUser == expectedUser, "render must substitute both DOMAIN and USER placeholders")
assert(renderedUser:find("'jane.doe'", 1, true), "rendered query must quote the user value")

local nilResult, missingErr = render.render(spn, {})
assert(nilResult == nil, "render without a domain must fail")
assert(missingErr:find("DOMAIN", 1, true), "missing domain error must name the placeholder")

local nilUserErr
nilResult, nilUserErr = render.render(userQuery, {domain = "corp.local"})
assert(nilResult == nil, "render without a declared user value must fail")
assert(nilUserErr:find("USER", 1, true), "missing user error must name the placeholder")

local undeclaredResult, undeclaredErr = render.render(spn, {domain = "corp.local", user = "jane.doe"})
assert(undeclaredResult == nil, "render must reject a user value when the query declares no USER placeholder")
assert(undeclaredErr:find("USER", 1, true), "undeclared user error must mention USER")

for i, entry in ipairs(queries.list()) do
  local values = {domain = "corp.local"}
  if render.declares(entry, "USER") then
    values.user = "jane.doe"
  end
  local out = render.render(entry, values)
  assert(out, "every shipped query must render with declared placeholders provided (" .. entry.name .. ")")
  assert(not out:find("{{", 1, true), "rendered shipped query must have no placeholders left (" .. entry.name .. ")")
end

local highlighted = render.highlight("MATCH (u {d: '{{DOMAIN}}'}) RETURN u", true)
assert(highlighted:find("\27[7m{{DOMAIN}}\27[0m", 1, true), "highlight must wrap placeholders in reverse video")
assert(render.highlight("{{DOMAIN}}", false) == "{{DOMAIN}}", "highlight disabled must return text unchanged")

io.write("rendertest: ok\n")
