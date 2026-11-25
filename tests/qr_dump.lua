local f = load([[
bit = {
    bxor = function(a, b) return a ~ b end,
    band = function(a, b) return a & b end,
    lshift = function(a, b) return a << b end,
    rshift = function(a, b) return a >> b end,
}
]])
f()

DuckIFruit = {}
isstring = function(v) return type(v) == "string" end

dofile(arg[1] .. "/lua/duck_ifruit/client/cl_qrcode.lua")

for i = 2, #arg do
    local result, err = DuckIFruit.QR.Encode(arg[i])
    if not result then
        print("ERR", arg[i], err)
    else
        print("QR", result.size, result.version, result.mask, arg[i])
        for y = 0, result.size - 1 do
            local row = {}
            for x = 0, result.size - 1 do row[#row + 1] = tostring(result.modules[y][x]) end
            print(table.concat(row))
        end
        print("END")
    end
end
