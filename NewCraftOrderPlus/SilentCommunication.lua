local _, NC = ...

-- NEWCRAFT+ 1.0.3
-- SILENT COMMUNICATION

local S = {}
NC.SilentCommunication = S

local recent = {}
local installed = false

local tracked = 0
local hidden = 0
local checked = 0
local restricted = 0
local lastRoute = "None"

local function Normalize(s)

    if issecretvalue and issecretvalue(s) then
        return nil
    end

    if type(s) ~= "string" then
        return nil
    end

    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
         :gsub("|r", "")

    s = s:gsub("\226\128\152", "'")
         :gsub("\226\128\153", "'")

    s = s:gsub("'", "")
         :gsub("%s+", " ")

    return s:match("^%s*(.-)%s*$"):lower()

end

local function Filter(_, _, text)

    if issecretvalue and issecretvalue(text) then

        restricted = restricted + 1

        return false

    end

    checked = checked + 1

    local key = Normalize(text)
    local expires = key and recent[key]

    if expires and expires >= GetTime() then

        hidden = hidden + 1

        return true

    end

    return false

end

local function Install()

    if installed then return end

    local modern = ChatFrameUtil
        and ChatFrameUtil.AddMessageEventFilter

    if type(modern) == "function" then

        installed = pcall(
            modern,
            "CHAT_MSG_SYSTEM",
            Filter
        )

    end

    if not installed
        and type(ChatFrame_AddMessageEventFilter)
            == "function" then

        installed = pcall(
            ChatFrame_AddMessageEventFilter,
            "CHAT_MSG_SYSTEM",
            Filter
        )

    end

end

function S.Track(target, source)

    if issecretvalue and issecretvalue(target) then
        return
    end

    if type(target) ~= "string"
        or target == "" then

        return

    end

    Install()

    local now = GetTime()

    for key, expires in pairs(recent) do

        if expires < now then
            recent[key] = nil
        end

    end

    local short =
        target:match("^[^-]+") or target

    for _, name in ipairs({target, short}) do

        local template =
            ERR_CHAT_PLAYER_NOT_FOUND_S

        if type(template) == "string" then

            local ok, msg = pcall(
                string.format,
                template,
                name
            )

            if ok then
                recent[Normalize(msg)] = now + 20
            end

        end

        local msg =
            "No player named '"
            .. name
            .. "' is currently playing."

        recent[Normalize(msg)] = now + 20

    end

    tracked = tracked + 1

    lastRoute = source .. " -> " .. target

end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local f = CreateFrame("Frame")

f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", Install)

-- ================================================================
-- PRIVATE DEVELOPER DIAGNOSTICS
-- Not registered in Public Edition.
-- ================================================================

if NC.IsPrivateEdition == true then

    SLASH_NCSILENTCOMMUNICATION1 = "/ncsilent"

    SlashCmdList.NCSILENTCOMMUNICATION = function()

        if type(NC.IsDeveloperMode) ~= "function"
            or not NC.IsDeveloperMode() then

            print(
                "|cFFF1C40F[NewCraft+]|r "
                .. "Enable Developer Mode first: /ncdebug on"
            )

            return

        end

        print(
            "|cFFF1C40F[NewCraft+]|r Silent filter: "
            .. tostring(installed)
            .. " | Sends: "
            .. tracked
            .. " | Hidden: "
            .. hidden
        )

        print(
            "|cFFF1C40F[NewCraft+]|r System checks: "
            .. checked
            .. " | Restricted: "
            .. restricted
        )

        print(
            "|cFFF1C40F[NewCraft+]|r Last route: "
            .. lastRoute
        )

    end

end