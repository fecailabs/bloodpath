local here = (arg and arg[0] or ""):match("(.*/)") or "./"
package.path = here .. "../lib/?.lua;" .. package.path
local queries = require("queries")
local cli = require("cli")

local function capture(argv)
  local tmp = os.tmpname()
  local file = io.open(tmp, "w")
  local previous = io.output()
  io.output(file)
  local code = cli.run(argv)
  io.output(previous)
  file:close()
  local reader = io.open(tmp, "r")
  local data = reader:read("*a")
  reader:close()
  os.remove(tmp)
  return data, code
end

assert(cli.run({"--help"}) == 0, "help must exit 0")
assert(cli.run({"-h"}) == 0, "short help must exit 0")
assert(cli.run({"--version"}) == 0, "version must exit 0")
local helpOut = capture({"--help"})
assert(helpOut:find("usage: bloodpath MODE", 1, true), "help must print a usage line")
assert(cli.run({}) == 2, "missing mode must exit non zero")
assert(cli.run({"frobnicate"}) == 2, "unknown mode must exit non zero")
assert(cli.run({"list", "--bogus"}) == 2, "unknown option must exit non zero")
assert(cli.run({"render", "-q"}) == 2, "option without a value must exit non zero")

local allOut, allCode = capture({"list"})
assert(allCode == 0, "list must exit 0")
for i, name in ipairs(queries.names()) do
  assert(allOut:find(name, 1, true), "list output must contain " .. name)
end
assert(allOut:find(queries.count() .. " queries", 1, true), "list must print the query count")

local aclOut, aclCode = capture({"list", "--category", "acl"})
assert(aclCode == 0, "category filter must exit 0")
assert(aclOut:find("genericall-to-da", 1, true), "acl filter must contain genericall-to-da")
assert(aclOut:find("dcsync-rights", 1, true), "acl filter must contain dcsync-rights")
assert(not aclOut:find("spn-accounts", 1, true), "acl filter must not contain inventory queries")
local aclCount = #queries.list("acl")
assert(aclOut:find(aclCount .. " queries", 1, true), "filtered list must print the filtered count")

local bogusCode = select(2, capture({"list", "--category", "bogus"}))
assert(bogusCode == 2, "unknown category must exit non zero")

local showOut, showCode = capture({"show", "-q", "localadmin-reachability"})
assert(showCode == 0, "show must exit 0")
assert(showOut:find("{{USER}}", 1, true), "show must print the USER placeholder text")
assert(showOut:find("{{DOMAIN}}", 1, true), "show must print the DOMAIN placeholder text")
assert(select(2, capture({"show"})) == 2, "show without -q must exit non zero")
assert(select(2, capture({"show", "-q", "nope"})) == 2, "show with unknown query must exit non zero")

local renderOut, renderCode = capture({"render", "-q", "spn-accounts", "-d", "corp.local"})
assert(renderCode == 0, "render must exit 0")
assert(renderOut:find("corp.local", 1, true), "render output must contain the domain value")
assert(not renderOut:find("{{", 1, true), "render output must not contain placeholder braces")
assert(select(2, capture({"render", "-q", "spn-accounts"})) == 2, "render without -d must exit non zero")
assert(select(2, capture({"render", "-q", "nope", "-d", "corp.local"})) == 2, "render with unknown query must exit non zero")
assert(select(2, capture({"render", "-q", "spn-accounts", "-d", "corp.local", "-u", "jane"})) == 2, "render must reject a user value for queries without USER")

local userOut, userCode = capture({"render", "-q", "localadmin-reachability", "-d", "corp.local", "-u", "jane.doe"})
assert(userCode == 0, "render with declared USER must exit 0")
assert(userOut:find("jane.doe", 1, true), "render output must contain the user value")

local validateOut, validateCode = capture({"validate"})
assert(validateCode == 0, "validate must exit 0 on the shipped registry")
assert(validateOut:find("registry ok", 1, true), "validate must print a success line")

assert(select(2, capture({"export"})) == 2, "export without -o must exit non zero")

local runDir = io.popen("mktemp -d"):read("l")
local okShell = runDir .. "/fakeshell"
local argsFile = runDir .. "/args.txt"
local okFile = io.open(okShell, "w")
okFile:write("#!/bin/sh\nprintf '%s\\n' \"$@\" > " .. argsFile .. "\nexit 0\n")
okFile:close()
os.execute("chmod +x " .. okShell)

local runCode = cli.run({"run", "-q", "spn-accounts", "-d", "corp.local", "--shell", okShell, "--uri", "neo4j://dc01.corp.local:7687", "--dbuser", "neo4j", "--dbpass", "hunter2"})
assert(runCode == 0, "run with a working fake shell must exit 0, got " .. tostring(runCode))
local reader = io.open(argsFile, "r")
local runArgs = reader:read("*a")
reader:close()
assert(runArgs:find("neo4j://dc01.corp.local:7687", 1, true), "fake shell must receive the uri")
assert(runArgs:find("corp.local", 1, true), "fake shell must receive the rendered query")
assert(runArgs:find("MATCH", 1, true), "fake shell must receive cypher text")
assert(runArgs:find("\n-u\n", 1, true), "dbuser flag must be passed through")
assert(runArgs:find("\nneo4j\n", 1, true), "dbuser value must be passed through")

local failShell = runDir .. "/failshell"
local failFile = io.open(failShell, "w")
failFile:write("#!/bin/sh\nexit 7\n")
failFile:close()
os.execute("chmod +x " .. failShell)
assert(cli.run({"run", "-q", "spn-accounts", "-d", "corp.local", "--shell", failShell}) == 7, "run must pass through the shell exit code")

assert(cli.run({"run", "-q", "spn-accounts", "-d", "corp.local", "--shell", runDir .. "/missing"}) == 3, "run with a missing shell binary must exit 3")
assert(select(2, capture({"run", "-q", "spn-accounts"})) == 2, "run without -d must exit non zero")
assert(select(2, capture({"run", "-q", "nope", "-d", "corp.local", "--shell", okShell})) == 2, "run with unknown query must exit non zero")

os.execute("rm -rf " .. runDir)

io.write("clitest: ok\n")
