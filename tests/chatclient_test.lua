local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

local clock = 100
RealTime = function() return clock end
IsValid = function(o) return type(o) == "table" and o.valid ~= false end
surface = setmetatable({}, { __index = function() return function() end end })
material = nil

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

local me = { valid = true, key = "76561198000000001", Nick = function() return "Me" end }
local bob = { valid = true, key = "76561198000000002", Nick = function() return "Bob" end }
LocalPlayer = function() return me end

Phone.PlayerKey = function(ply) return ply.key end
Phone.FindPlayer = function(key) return key == bob.key and bob or nil end
Phone.Media = { IsJpeg = function() return true end }
Phone.Sys = { Get = function() return Stubs.airplane == true end }
Phone.RegisterApp = function() end
Phone.OnReady = function(callback) Stubs.onReady = callback end
Phone.Unread = 0

local notifications = {}
Phone.PushNotification = function(app, title, text) notifications[#notifications + 1] = { app = app, title = title, text = text } end
Phone.Toast = function() end

for name, default in pairs({ ifruit_readreceipts = "1" }) do CreateConVar(name, default) end
GetConVar = function(name) return Stubs.convars[name] end

dofile(root .. "/lua/duck_ifruit/client/cl_net.lua")

local function fromBob(text, ts)
    Stubs.deliver("IFruit_Chat", nil, bob.key, "Bob", me.key, text, ts)
end

local function sentNames()
    local names = {}

    for _, message in ipairs(Stubs.toServer) do names[#names + 1] = message.name end

    return names
end

fromBob("hello", 1000)
check("a message that arrives while the chat is closed counts as unread", Phone.ChatUnread[bob.key] == 1 and Phone.Unread == 1)
check("it becomes a notification of the app", notifications[1] and notifications[1].app == "whatup" and notifications[1].text == "hello")
check("the phone tells the server the message was delivered", table.concat(sentNames(), ","):find("IFruit_ChatRecv", 1, true) ~= nil)

fromBob("again", 1001)
check("unread messages add up per conversation", Phone.ChatUnread[bob.key] == 2 and Phone.Unread == 2)

Phone.RequestThreads()
check("the thread list carries the unread count", Phone.Threads[1].unread == 2)

Stubs.toServer = {}
Phone.RequestChat(bob.key)
Phone.MarkChatRead(bob.key)
check("opening the chat clears the unread messages", Phone.ChatUnread[bob.key] == 0 and Phone.Unread == 0)
check("a read receipt goes out for the latest message", sentNames()[1] == "IFruit_ChatRead")

Stubs.toServer = {}
GetConVar("ifruit_readreceipts"):SetString("0")
fromBob("private", 1002)
Phone.MarkChatRead(bob.key)
local names = table.concat(sentNames(), ",")
check("with read receipts off nothing says the message was read", names:find("IFruit_ChatRead", 1, true) == nil)
GetConVar("ifruit_readreceipts"):SetString("1")

Stubs.deliver("IFruit_Chat", nil, me.key, "Me", bob.key, "mine", 2000)
Stubs.deliver("IFruit_Chat", nil, me.key, "Me", bob.key, "mine two", 2005)
Phone.LoadChat(bob.key)
local history = Phone.ChatHist[bob.key]
check("my messages start as sent", history[#history].s == nil)

Phone.ApplyReceipt(bob.key, 2000, 1)
Phone.LoadChat(bob.key)
history = Phone.ChatHist[bob.key]
check("a delivery receipt only marks messages up to its time", history[#history - 1].s == 1 and history[#history].s == nil)

Phone.ApplyReceipt(bob.key, 2005, 2)
Phone.ApplyReceipt(bob.key, 2005, 1)
Phone.LoadChat(bob.key)
history = Phone.ChatHist[bob.key]
check("a read receipt wins over a later delivery receipt", history[#history].s == 2)

Stubs.deliver("IFruit_ChatTypingState", nil, bob.key, true)
check("typing shows for a few seconds", Phone.IsTyping(bob.key))
clock = clock + 7
check("typing expires", not Phone.IsTyping(bob.key))

Stubs.files["duck_ifruit/chats/" .. me.key .. "_" .. bob.key .. ".json"] = util.TableToJSON({ name = "Bob", msgs = { { f = bob.key, t = "x", ts = 5 } }, unread = 3 })
Phone.Unread = 0
Stubs.onReady()
check("the total unread count is rebuilt from the saved chats", Phone.Unread == 3)

local reads, realRead = 0, file.Read
file.Read = function(...) reads = reads + 1 return realRead(...) end
file.Time = function() return Stubs.mtime or 1 end
Phone.RequestThreads()
local afterFirst = reads
Phone.RequestThreads()
check("an unchanged conversation is not parsed again", reads == afterFirst)
Stubs.mtime = 2
Phone.RequestThreads()
check("a changed conversation is parsed again", reads > afterFirst)
file.Read = realRead

Stubs.airplane = true
Stubs.toServer = {}
Phone.SendMessage(bob.key, "hi")
check("airplane mode stops messages on the phone itself", #Stubs.toServer == 0)

counter.finish()
