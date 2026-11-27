local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

DuckIFruit = {}

for _, path in ipairs({
    "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "shared/sh_media.lua",
    "server/sv_util.lua", "server/sv_settings.lua", "server/sv_moderation.lua", "server/sv_chat.lua", "server/sv_system.lua", "server/sv_status.lua",
}) do
    Stubs.load(root, path)
end

local deliver, messagesTo, lastTo, makePlayer = Stubs.deliver, Stubs.messagesTo, Stubs.lastTo, Stubs.makePlayer
local advance = Stubs.advance
local Phone = DuckIFruit

local function readFile(name)
    local handle = assert(io.open(Stubs.dir .. "/fixtures/" .. name, "rb"))
    local data = handle:read("*a")
    handle:close()
    return data
end

local thumb, photo, huge = readFile("photo_thumb.jpg"), readFile("photo.jpg"), readFile("huge.jpg")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local A = makePlayer("A", "7656119800000011", { lang = "en" })
local B = makePlayer("B", "7656119800000022", { lang = "de" })

local function sendImage(from, targetKey, text, id, data)
    deliver("IFruit_MsgImage", from, targetKey, text, id, #data, data)
end

advance(10)
sendImage(A, B.key, "look", 7, thumb)
local relayed = lastTo(B, "IFruit_ChatImage")
check("a valid photo reaches the recipient", relayed ~= nil and relayed.values[1] == A.key and relayed.values[4] == "look" and relayed.values[7] == thumb)
local ack = lastTo(A, "IFruit_ChatAck")
check("the sender gets an ok acknowledgement with the id", ack.values[1] == 7 and ack.values[2] == true and ack.values[4] > 0)
check("the sender does not get the photo back", lastTo(A, "IFruit_ChatImage") == nil)

sendImage(A, B.key, "again", 8, thumb)
check("a second photo right away is refused", lastTo(A, "IFruit_ChatAck").values[2] == false and lastTo(A, "IFruit_ChatAck").values[1] == 8)

advance(10)
sendImage(A, B.key, "", 9, photo)
check("a photo larger than the chat size is refused", lastTo(A, "IFruit_ChatAck").values[2] == false and lastTo(B, "IFruit_ChatImage").values[2] ~= nil)

advance(10)
local relayedBefore = #messagesTo(B, "IFruit_ChatImage")
sendImage(A, B.key, "", 10, string.rep("x", 5000))
check("data that is not a jpeg is refused", lastTo(A, "IFruit_ChatAck").values[2] == false and #messagesTo(B, "IFruit_ChatImage") == relayedBefore)

advance(10)
deliver("IFruit_MsgImage", A, B.key, "", 11, 50000)
check("an oversized declared length is refused", lastTo(A, "IFruit_ChatAck").values[2] == false and #messagesTo(B, "IFruit_ChatImage") == relayedBefore)

advance(10)
sendImage(A, "7656119800000099", "", 12, thumb)
check("an offline target is refused with a translated message", lastTo(A, "IFruit_ChatAck").values[2] == false and lastTo(A, "IFruit_ChatAck").values[3] == "That person is offline")

advance(10)
Phone.SetSetting("chat.images", false)
sendImage(A, B.key, "", 13, thumb)
check("the operator switch turns attachments off", lastTo(A, "IFruit_ChatAck").values[2] == false)
Phone.SetSetting("chat.images", true)

advance(10)
Phone.SetSetting("moderation.blockedWords", "forbidden")
sendImage(A, B.key, "this is forbidden", 14, thumb)
check("the caption goes through moderation", lastTo(A, "IFruit_ChatAck").values[2] == false)
Phone.SetSetting("moderation.blockedWords", "")


advance(10)
deliver("IFruit_Airplane", B, true)
local beforeB = #messagesTo(B, "IFruit_Chat")
deliver("IFruit_Msg", A, B.key, "while you were away")
check("the sender sees the message even when the other phone is in airplane mode", messagesTo(A, "IFruit_Chat")[#messagesTo(A, "IFruit_Chat")].values[4] == "while you were away")
check("a phone in airplane mode receives nothing", #messagesTo(B, "IFruit_Chat") == beforeB)

sendImage(A, B.key, "", 15, thumb)
check("photos are refused while the other phone is in airplane mode", lastTo(A, "IFruit_ChatAck").values[2] == false)

advance(1)
deliver("IFruit_Airplane", B, false)
local delivered = messagesTo(B, "IFruit_Chat")
check("leaving airplane mode delivers what was held", #delivered == beforeB + 1 and delivered[#delivered].values[4] == "while you were away")

advance(1)
deliver("IFruit_ChatRecv", B, A.key, 1234)
local status = lastTo(A, "IFruit_ChatStatus")
check("a delivery receipt reaches the sender", status and status.values[1] == B.key and status.values[2] == 1234 and status.values[3] == 1)

advance(1)
deliver("IFruit_ChatRead", B, A.key, 1234)
status = lastTo(A, "IFruit_ChatStatus")
check("a read receipt reaches the sender", status.values[3] == 2)

advance(1)
deliver("IFruit_ChatTyping", B, A.key, true)
local typing = lastTo(A, "IFruit_ChatTypingState")
check("typing reaches the other person", typing and typing.values[1] == B.key and typing.values[2] == true)

advance(1)
deliver("IFruit_Airplane", A, true)
advance(1)
local before = #messagesTo(B, "IFruit_ChatTypingState")
deliver("IFruit_ChatTyping", A, B.key, true)
check("a phone in airplane mode does not signal typing", #messagesTo(B, "IFruit_ChatTypingState") == before)
deliver("IFruit_Airplane", A, false)

advance(1)
Phone.SetSetting("chat.enabled", false)
local typingBefore = #messagesTo(A, "IFruit_ChatTypingState")
advance(1)
deliver("IFruit_ChatTyping", B, A.key, true)
check("typing is not relayed while chat is disabled", #messagesTo(A, "IFruit_ChatTypingState") == typingBefore)
Phone.SetSetting("chat.enabled", true)

advance(1)
deliver("IFruit_Airplane", B, true)
advance(1)
deliver("IFruit_Msg", A, B.key, "held for a leaver")
Stubs.hooks["PlayerDisconnected"]["DuckIFruit.DropPendingChat"](B)
local heldBefore = #messagesTo(B, "IFruit_Chat")
deliver("IFruit_Airplane", B, false)
check("a disconnected player's held messages are dropped", #messagesTo(B, "IFruit_Chat") == heldBefore)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
