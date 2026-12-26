local runnerPath = (arg and arg[0] or ""):match("(.*/)") or "./"
local pipe = io.popen("ls " .. runnerPath .. "*test.lua 2>/dev/null | sort")
local names = {}
for name in pipe:lines() do
  names[#names + 1] = name
end
pipe:close()
if #names == 0 then
  io.stderr:write("runtests: no test files found under " .. runnerPath .. "\n")
  os.exit(1)
end
local failed = 0
for i, name in ipairs(names) do
  io.write("== " .. name .. " ==\n")
  local func, loadErr = loadfile(name)
  if not func then
    io.write("FAIL (load error: " .. tostring(loadErr) .. ")\n")
    failed = failed + 1
  else
    local ok, runErr = pcall(func)
    if ok then
      io.write("PASS\n")
    else
      io.write("FAIL (" .. tostring(runErr) .. ")\n")
      failed = failed + 1
    end
  end
end
io.write(string.format("summary: %d/%d test files passed\n", #names - failed, #names))
if failed > 0 then
  os.exit(1)
end
os.exit(0)
