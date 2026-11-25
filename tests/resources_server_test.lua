local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local added = {}
resource = { AddSingleFile = function(path) added[#added + 1] = path end }
file.Find = function(pattern)
    if pattern == "models/duck_ifruit/*" then return { "phone.mdl", "phone.vvd", "phone.dx90.vtx" } end
    if pattern == "materials/models/duck_ifruit/*" then return { "phone_body.vmt" } end
    return {}
end

DuckIFruit = {}
Stubs.load(root, "shared/sh_framework.lua")
Stubs.load(root, "server/sv_resources.lua")

local set = {}
for _, path in ipairs(added) do set[path] = true end

check("the model files are sent to clients", set["models/duck_ifruit/phone.mdl"] and set["models/duck_ifruit/phone.vvd"] and set["models/duck_ifruit/phone.dx90.vtx"])
check("the material files are sent to clients", set["materials/models/duck_ifruit/phone_body.vmt"])
check("nothing else is registered", #added == 4)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
