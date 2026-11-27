local Phone = DuckIFruit

Phone.NetStrings = {
    "IFruit_State",
    "IFruit_Notify",
    "IFruit_Close",

    "IFruit_ReqFeed",
    "IFruit_Feed",
    "IFruit_PostUpdate",
    "IFruit_PostRemoved",
    "IFruit_Like",
    "IFruit_Comment",
    "IFruit_DeletePost",

    "IFruit_UpBegin",
    "IFruit_UpAck",
    "IFruit_UpChunk",
    "IFruit_UpDone",
    "IFruit_MediaReq",
    "IFruit_MediaData",

    "IFruit_ReqVideos",
    "IFruit_Videos",

    "IFruit_Msg",
    "IFruit_Chat",
    "IFruit_MsgImage",
    "IFruit_ChatImage",
    "IFruit_ChatAck",
    "IFruit_ChatRecv",
    "IFruit_ChatRead",
    "IFruit_ChatStatus",
    "IFruit_ChatTyping",
    "IFruit_ChatTypingState",

    "IFruit_CallDial",
    "IFruit_CallReply",
    "IFruit_CallEnd",
    "IFruit_CallOptions",
    "IFruit_CallState",
    "IFruit_Airplane",

    "IFruit_CircleSet",
    "IFruit_StatusReq",
    "IFruit_StatusFeed",
    "IFruit_StatusPost",
    "IFruit_StatusResult",
    "IFruit_StatusView",
    "IFruit_StatusDelete",
    "IFruit_StatusImgReq",
    "IFruit_StatusImg",
    "IFruit_StatusPing",
}

Phone.APIVersion = 1

if SERVER then
    for _, name in ipairs(Phone.NetStrings) do
        util.AddNetworkString(name)
    end
end
