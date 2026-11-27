local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local counter = Stubs.counter()
local check = counter.check

local function listLuaFiles()
    local handle = io.popen('find "' .. root .. '/lua" -name "*.lua"')
    local files = {}

    for line in handle:lines() do files[#files + 1] = line end

    handle:close()

    return files
end

local function materialBlocks(source)
    local blocks = {}

    for block in string.gmatch(source, "CreateMaterial%b()") do blocks[#blocks + 1] = block end

    return blocks
end

local screenCopies, renderViews = 0, 0
local offenders = {}

for _, path in ipairs(listLuaFiles()) do
    local handle = io.open(path)
    local source = handle:read("*a")
    handle:close()

    for _, block in ipairs(materialBlocks(source)) do
        if string.find(block, "_rt_FullFrameFB", 1, true) then
            screenCopies = screenCopies + 1

            if string.find(block, "$vertexalpha", 1, true) then offenders[#offenders + 1] = path .. " (screen copy)" end
        end
    end

    if string.find(source, "render.RenderView", 1, true) then
        renderViews = renderViews + 1

        local usesAlphaDepth = string.find(source, "SetWriteDepthToDestAlpha(false)", 1, true)
        local blends = false

        for _, block in ipairs(materialBlocks(source)) do
            if string.find(block, "$vertexalpha", 1, true) and string.find(block, "GetName()", 1, true) then blends = true end
        end

        if blends or not usesAlphaDepth then offenders[#offenders + 1] = path .. " (render view)" end
    end
end

check("the addon has screen copy materials to protect", screenCopies >= 2)
check("the addon has render target views to protect", renderViews >= 2)
check("no screen copy or render view blends with the depth that the engine stores in alpha: " .. table.concat(offenders, ", "), #offenders == 0)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
