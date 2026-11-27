local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local counter = Stubs.counter()
local check = counter.check

local clock = 100
RealTime = function() return clock end

DuckIFruit = {}
local Phone = DuckIFruit

dofile(root .. "/lua/duck_ifruit/client/cl_helpers.lua")

check("the first press only arms", Phone.Confirm("x") == false)
check("the second press inside the window confirms", Phone.Confirm("x") == true)
check("a confirmation is used up", Phone.Confirm("x") == false)

clock = clock + 10
check("a late second press arms again", Phone.Confirm("x") == false)
check("different ids do not confirm each other", Phone.Confirm("y") == false)

check("the window starts at the top while the selection fits", Phone.WindowStart(3, 10, 5) == 1)
check("the window follows the selection down", Phone.WindowStart(8, 10, 5) == 4)
check("the window never passes the end", Phone.WindowStart(10, 10, 5) == 6)
check("a short list starts at one", Phone.WindowStart(2, 3, 5) == 1)

counter.finish()
