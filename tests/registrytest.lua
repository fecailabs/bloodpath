local here = (arg and arg[0] or ""):match("(.*/)") or "./"
package.path = here .. "../lib/?.lua;" .. package.path
local queries = require("queries")

local requiredNames = {
  "kerberoastable-path",
  "asrep-path",
  "unconstrained-delegation",
  "genericall-to-da",
  "dcsync-rights",
  "gpo-abuse",
  "nopreauth-computers",
  "passnotreq-users",
  "trusted-delegation",
  "spn-accounts",
  "password-last-set",
  "sqladmin-mapping",
  "localadmin-reachability",
}

local entries = queries.list()
assert(#entries >= 14, "registry must ship at least 14 queries, found " .. #entries)

local seen = {}
for i, entry in ipairs(entries) do
  local label = "entry " .. i
  assert(type(entry.name) == "string" and #entry.name > 0, label .. " must have a non empty name")
  assert(entry.name:match("^[a-z0-9-]+$"), label .. " name must be lowercase with hyphens only")
  assert(not seen[entry.name], "duplicate query name: " .. entry.name)
  seen[entry.name] = true
  assert(type(entry.category) == "string" and #entry.category > 0, entry.name .. " must have a category")
  assert(type(entry.description) == "string" and #entry.description > 0, entry.name .. " must have a description")
  assert(type(entry.cypher) == "string" and #entry.cypher > 0, entry.name .. " must have cypher text")
  assert(entry.cypher:find("%f[%a]MATCH%f[%A]"), entry.name .. " must contain a MATCH clause")
  assert(entry.cypher:find("%f[%a]RETURN%f[%A]"), entry.name .. " must contain a RETURN clause")
  assert(entry.cypher:find("{{%u+}}"), entry.name .. " must declare at least one placeholder")
end

for i, name in ipairs(requiredNames) do
  assert(queries.get(name), "required query missing from registry: " .. name)
end

local names = queries.names()
assert(#names == #entries, "queries.names must cover every entry")

local categories = queries.categories()
assert(#categories >= 1, "registry must expose at least one category")
local categorySeen = {}
for i, entry in ipairs(entries) do
  categorySeen[entry.category] = true
end
for i, cat in ipairs(categories) do
  assert(categorySeen[cat], "category " .. cat .. " must come from a registry entry")
  categorySeen[cat] = nil
end
for cat in pairs(categorySeen) do
  error("category " .. cat .. " missing from queries.categories")
end

local attackpath = queries.list("attackpath")
assert(#attackpath >= 2, "attackpath category must have entries")
for i, entry in ipairs(attackpath) do
  assert(entry.category == "attackpath", "filtered list must only return matching categories")
end

assert(queries.get("no-such-query") == nil, "unknown lookup must return nil")

io.write("registrytest: ok (" .. #entries .. " queries, " .. #categories .. " categories)\n")
