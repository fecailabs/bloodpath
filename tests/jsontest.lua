local here = (arg and arg[0] or ""):match("(.*/)") or "./"
package.path = here .. "../lib/?.lua;" .. package.path
local json = require("json")

assert(json.encode({}) == "[]", "empty table must encode as empty array")
assert(json.encode({1, 2, 3}) == "[1,2,3]", "array must keep element order")
assert(json.encode({-7}) == "[-7]", "negative integer must encode verbatim")
assert(json.encode(true) == "true")
assert(json.encode(false) == "false")
assert(json.encode(nil) == "null")
assert(json.encode("plain") == '"plain"')

local fixture = {
  version = "0.1.0",
  count = 2,
  ratio = 0.5,
  active = true,
  dead = false,
  tags = {"a", "b"},
  meta = {z = "last", a = "first"},
}
local expected = '{"active":true,"count":2,"dead":false,"meta":{"a":"first","z":"last"},"ratio":0.5,"tags":["a","b"],"version":"0.1.0"}'
assert(json.encode(fixture) == expected, "object fixture must encode with sorted keys exactly as expected")

local escapeFixture = {msg = "he said \"hi\"\n\tend"}
local escapeExpected = '{"msg":"he said \\"hi\\"\\n\\tend"}'
assert(json.encode(escapeFixture) == escapeExpected, "quotes and control characters must be escaped")

local controlFixture = {bell = "\1"}
assert(json.encode(controlFixture) == '{"bell":"\\u0001"}', "unlisted control characters must use unicode escapes")

local okEnc, errEnc = pcall(json.encode, {fn = print})
assert(not okEnc, "functions must not encode")
assert(tostring(errEnc):find("cannot encode", 1, true), "function encode error must be descriptive")

local okNum, errNum = pcall(json.encode, {v = 0 / 0})
assert(not okNum, "non finite numbers must not encode")

io.write("jsontest: ok\n")
