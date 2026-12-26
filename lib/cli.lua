local queries = require("queries")
local render = require("render")
local validate = require("validate")
local json = require("json")

local cli = {}

local VERSION = "0.1.0"

local function fail(code, message)
  io.stderr:write("bloodpath: " .. message .. "\n")
  return code
end

local function shellquote(value)
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function binaryAvailable(path)
  local check
  if path:find("/", 1, true) then
    check = "test -x " .. shellquote(path)
  else
    check = "command -v " .. shellquote(path) .. " >/dev/null 2>&1"
  end
  return os.execute(check) == true
end

local usageText = [[bloodpath 0.1.0 - BloodHound attack path query toolkit

usage: bloodpath MODE [OPTIONS]

modes:
  list [-c CATEGORY]              list registry entries, optionally filtered
  show -q NAME                    print a query with {{PLACEHOLDER}} marks highlighted
  render -q NAME -d DOMAIN [-u USER]
                                  substitute placeholders and print the final cypher
  validate                        offline syntax check over the whole registry
  export -o FILE [--json]         dump the registry (text by default, JSON with --json)
  run -q NAME -d DOMAIN [-u USER] render a query and execute it via cypher-shell

options:
  -q, --query NAME     registry query name
  -d, --domain VALUE   value for the {{DOMAIN}} placeholder
  -u, --user VALUE     value for the {{USER}} placeholder (declared queries only)
  -c, --category NAME  category filter for list
  -o, --output FILE    export target, "-" writes to stdout
      --json           export machine readable JSON instead of text
      --shell PATH     path to the external cypher-shell binary
      --uri URI        neo4j address, default neo4j://localhost:7687
      --dbuser NAME    cypher-shell user
      --dbpass PASS    cypher-shell password
  -h, --help           show this help
      --version        print version

exit codes: 0 ok, 1 validate problems, 2 usage or unknown query, 3 shell binary missing.
]]

local function printUsage()
  io.write(usageText)
end

local function cmdList(o)
  if o.category then
    local known = false
    for i, cat in ipairs(queries.categories()) do
      if cat == o.category then
        known = true
        break
      end
    end
    if not known then
      return fail(2, "unknown category: " .. o.category)
    end
  end
  local entries = queries.list(o.category)
  table.sort(entries, function(a, b)
    return a.name < b.name
  end)
  local nameWidth = #"name"
  local categoryWidth = #"category"
  for i, entry in ipairs(entries) do
    if #entry.name > nameWidth then
      nameWidth = #entry.name
    end
    if #entry.category > categoryWidth then
      categoryWidth = #entry.category
    end
  end
  io.write(string.format("%-" .. nameWidth .. "s  %-" .. categoryWidth .. "s  %s\n", "name", "category", "description"))
  for i, entry in ipairs(entries) do
    io.write(string.format("%-" .. nameWidth .. "s  %-" .. categoryWidth .. "s  %s\n", entry.name, entry.category, entry.description))
  end
  io.write(string.format("%d queries\n", #entries))
  return 0
end

local function lookupQuery(name)
  if not name then
    return nil, "query name required, pass -q NAME"
  end
  local entry = queries.get(name)
  if not entry then
    return nil, "unknown query: " .. name
  end
  return entry, nil
end

local function cmdShow(o)
  local entry, err = lookupQuery(o.query)
  if not entry then
    return fail(2, err)
  end
  io.write(entry.name .. " (" .. entry.category .. ")\n")
  io.write(entry.description .. "\n\n")
  local highlightOn = os.getenv("NO_COLOR") == nil
  io.write(render.highlight(entry.cypher, highlightOn) .. "\n")
  return 0
end

local function cmdRender(o)
  local entry, err = lookupQuery(o.query)
  if not entry then
    return fail(2, err)
  end
  if not o.domain then
    return fail(2, "render requires -d DOMAIN")
  end
  local rendered, renderErr = render.render(entry, {domain = o.domain, user = o.user})
  if not rendered then
    return fail(2, renderErr)
  end
  io.write(rendered .. "\n")
  return 0
end

local function cmdValidate()
  local entries = queries.list()
  io.write("checking " .. #entries .. " queries\n")
  local ok, report = validate.checkRegistry(entries)
  for i, line in ipairs(report) do
    io.write(line .. "\n")
  end
  if not ok then
    io.write(string.format("validate: %d problem(s)\n", #report))
    return 1
  end
  io.write("registry ok: " .. #entries .. " queries validated\n")
  return 0
end

function cli.exportJson(entries)
  local list = {}
  for i, entry in ipairs(entries) do
    list[i] = {
      name = entry.name,
      category = entry.category,
      description = entry.description,
      placeholders = render.placeholders(entry),
      cypher = entry.cypher,
    }
  end
  return json.encode({tool = "bloodpath", version = VERSION, queries = list})
end

local function exportText(entries)
  local parts = {}
  for i, entry in ipairs(entries) do
    parts[#parts + 1] = entry.name .. "\t" .. entry.category .. "\t" .. entry.description .. "\n"
  end
  return table.concat(parts)
end

local function cmdExport(o)
  if not o.output then
    return fail(2, "export requires -o FILE")
  end
  local content = o.json and cli.exportJson(queries.list()) or exportText(queries.list())
  if o.output == "-" then
    io.write(content)
    return 0
  end
  local file, err = io.open(o.output, "w")
  if not file then
    return fail(1, "cannot open " .. o.output .. ": " .. tostring(err))
  end
  file:write(content)
  file:close()
  return 0
end

local function cmdRun(o)
  local entry, err = lookupQuery(o.query)
  if not entry then
    return fail(2, err)
  end
  if not o.domain then
    return fail(2, "run requires -d DOMAIN")
  end
  local rendered, renderErr = render.render(entry, {domain = o.domain, user = o.user})
  if not rendered then
    return fail(2, renderErr)
  end
  local shell = o.shell or "cypher-shell"
  if not binaryAvailable(shell) then
    return fail(3, "cypher-shell binary not found: " .. shell .. ", pass --shell /path/to/cypher-shell")
  end
  local uri = o.uri or "neo4j://localhost:7687"
  local command = shellquote(shell) .. " -a " .. shellquote(uri) .. " --format plain"
  if o.dbuser then
    command = command .. " -u " .. shellquote(o.dbuser)
  end
  if o.dbpass then
    command = command .. " -p " .. shellquote(o.dbpass)
  end
  command = command .. " " .. shellquote(rendered)
  io.stderr:write("bloodpath: executing: " .. command .. "\n")
  local ok, kind, code = os.execute(command)
  if ok == true then
    return 0
  end
  if kind == "exit" and type(code) == "number" and code > 0 then
    return code
  end
  return 1
end

local valueOptions = {
  ["-q"] = "query", ["--query"] = "query",
  ["-d"] = "domain", ["--domain"] = "domain",
  ["-u"] = "user", ["--user"] = "user",
  ["-c"] = "category", ["--category"] = "category",
  ["-o"] = "output", ["--output"] = "output",
  ["--shell"] = "shell",
  ["--uri"] = "uri",
  ["--dbuser"] = "dbuser",
  ["--dbpass"] = "dbpass",
}

local flagOptions = {
  ["--json"] = "json",
  ["-h"] = "help", ["--help"] = "help",
  ["--version"] = "version",
}

function cli.run(argv)
  argv = argv or {}
  local mode = nil
  local o = {}
  local i = 1
  while i <= #argv do
    local token = argv[i]
    local valueName = valueOptions[token]
    if flagOptions[token] then
      o[flagOptions[token]] = true
    elseif valueName then
      if i + 1 > #argv then
        return fail(2, "option " .. token .. " requires a value")
      end
      i = i + 1
      o[valueName] = argv[i]
    elseif token:sub(1, 1) == "-" then
      return fail(2, "unknown option: " .. token)
    elseif mode == nil then
      mode = token
    else
      return fail(2, "unexpected argument: " .. token)
    end
    i = i + 1
  end
  if o.version then
    io.write("bloodpath " .. VERSION .. "\n")
    return 0
  end
  if o.help or mode == nil then
    if mode == nil and not o.help then
      io.stderr:write(usageText)
      return 2
    end
    printUsage()
    return 0
  end
  local handlers = {
    list = cmdList,
    show = cmdShow,
    render = cmdRender,
    validate = function() return cmdValidate() end,
    export = cmdExport,
    run = cmdRun,
  }
  local handler = handlers[mode]
  if not handler then
    return fail(2, "unknown mode: " .. mode)
  end
  return handler(o)
end

cli.version = VERSION

return cli
