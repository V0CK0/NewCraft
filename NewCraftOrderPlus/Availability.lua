
local ADDON_NAME, NC = ...

NC.Availability = {}
local A = NC.Availability

-- ================================================================
-- REGISTERED NEWCRAFT CHARACTERS
-- ================================================================

local CONTACTS = {

    -- NOTIFICATION ROUTING FIX 164
    -- Owner character, independent of crafting catalog.

    "Azeritesmage-Drak'thul",

    -- Add real NewCraft characters before public release.
}

local PREFIX = "NCOrderPlusV1"
local REFRESH, RETRY, TIMEOUT, TTL = 30, 120, 8, 75

local colors = {
    ONLINE = "55DD88",
    BUSY = "F1C40F",
    AWAY = "FFB74D",
    OFFLINE = "FF6666",
    UNKNOWN = "999999",
    DUNGEON = "60A5FA",
    RAID = "BF80FF",
    PVP = "F078A0"
}

local descriptions = {
    ONLINE = "Crafter is available for orders.",
    BUSY = "Crafter is processing orders.",
    AWAY = "Crafter is temporarily away.",
    OFFLINE = "Crafter is not accepting orders.",
    UNKNOWN = "Availability could not be verified.",
    DUNGEON = "Crafter is in a dungeon. Expect a delay.",
    RAID = "Crafter is raiding. Expect a delay.",
    PVP = "Crafter is in PvP. Expect a delay."
}

local manualStates = {
    ONLINE = true,
    BUSY = true,
    AWAY = true,
    OFFLINE = true
}

A.Colors = colors
A.Descriptions = descriptions

local registered, filterInstalled = false, false

local cache, pending, nextRequest, lastRequest, lastReply =
    {}, {}, {}, {}, {}

local suppressed = {}
local sequence, nextSend = 0, 0

local hookedPanel, shownRecipe, shownText
local shownStatus = "UNKNOWN"

local Tick

-- ================================================================
-- CHAT
-- ================================================================

local function Print(text)

    print(
        "|cFFF1C40F[NewCraft+]|r "
        .. tostring(text)
    )

end

local function Secret(v)

    return type(issecretvalue) == "function"
        and issecretvalue(v)

end

-- ================================================================
-- DATABASE
-- ================================================================

local function DB()

    if type(NewCraftOrderPlusDB) ~= "table" then
        NewCraftOrderPlusDB = {}
    end

    if type(NewCraftOrderPlusDB.availability) ~= "table" then
        NewCraftOrderPlusDB.availability = {}
    end

    local d = NewCraftOrderPlusDB.availability

    if type(d.contacts) ~= "table" then
        d.contacts = {}
    end

    if not manualStates[d.status] then
        d.status = "ONLINE"
    end

    if type(d.enabled) ~= "boolean" then
        d.enabled = false
    end

    if type(d.autoAFK) ~= "boolean" then
        d.autoAFK = true
    end

    if type(d.autoActivity) ~= "boolean" then
        d.autoActivity = true
    end

    return d

end

function A.GetSettings()
    return DB()
end

function A.IsSilent()
    return filterInstalled
end

function A.IsRegistered()
    return registered
end

-- ================================================================
-- CHARACTER NAME
-- ================================================================

local function FullName(name)

    if Secret(name) or type(name) ~= "string" then
        return nil
    end

    name = name:gsub("%s+", "")

    if name == ""
        or #name > 100
        or name:find("[|%c]") then

        return nil

    end

    if not name:find("-", 1, true) then

        local realm = GetNormalizedRealmName()

        if not realm or realm == "" then
            return nil
        end

        name = name .. "-" .. realm

    end

    if not name:match("^[^-]+%-.+$") then
        return nil
    end

    return name

end

local function Key(name)

    name = FullName(name)

    return name
        and name:gsub("'", ""):lower()
        or nil

end

function A.GetPlayerName()

    local name, realm = UnitFullName("player")

    if not name then
        return nil
    end

    if not realm or realm == "" then
        realm = GetNormalizedRealmName()
    end

    if not realm or realm == "" then
        return nil
    end

    return FullName(name .. "-" .. realm)

end

-- ================================================================
-- PLACEHOLDER PROTECTION
-- ================================================================

local placeholders = {
    crafter = true,
    character = true,
    craftername = true,
    menopostavy = true,
    menocraftera = true
}

local function IsPlaceholder(name)

    local key = Key(name)

    return not key
        or placeholders[key:match("^[^-]+")]

end

-- ================================================================
-- TRUSTED CONTACTS
-- ================================================================

local function Contacts(crafter)

    local list, seen = {}, {}

    local function Add(name)

        name = FullName(name)

        if not name or IsPlaceholder(name) then
            return
        end

        local key = Key(name)

        if not seen[key] then

            seen[key] = true
            list[#list + 1] = name

        end

    end

    for _, name in ipairs(CONTACTS) do
        Add(name)
    end

    for _, name in ipairs(DB().contacts) do
        Add(name)
    end

    Add(crafter)

    return list

end

-- ================================================================
-- AUTOMATIC ACTIVITY DETECTION
-- ================================================================

function A.GetNotificationContacts(crafter)

    return Contacts(crafter)

end

local function LocalStatus()
    if NC.IsPrivateEdition ~= true then return nil end

    local d = DB()

    if not d.enabled then
        return nil
    end

    -- Manual states have priority.

    if d.status ~= "ONLINE" then
        return d.status
    end

    -- Automatic AFK detection.

    if d.autoAFK then

        local ok, afk = pcall(
            UnitIsAFK,
            "player"
        )

        if ok and not Secret(afk) and afk then
            return "AWAY"
        end

    end

    -- Automatic Dungeon / Raid / PvP detection.

    if d.autoActivity then

        local ok, inside, kind = pcall(
            IsInInstance
        )

        if ok
            and not Secret(inside)
            and not Secret(kind)
            and inside then

            if kind == "party" then
                return "DUNGEON"
            end

            if kind == "raid" then
                return "RAID"
            end

            if kind == "arena" or kind == "pvp" then
                return "PVP"
            end

        end

    end

    return "ONLINE"

end

function A.GetLocalStatus()

    return LocalStatus() or "UNKNOWN"

end

-- ================================================================
-- SILENT MODE
-- ================================================================

local function ErrorMessages(target)

    local result = {}

    local template =
        _G.ERR_CHAT_PLAYER_NOT_FOUND_S

    if type(template) ~= "string" then
        return result
    end

    for _, name in ipairs({

        target,

        target:match("^[^-]+"),

        (target:gsub("'", ""))

    }) do

        local ok, msg = pcall(
            string.format,
            template,
            name
        )

        if ok then
            result[#result + 1] = msg:lower()
        end

    end

    return result

end

local function ChatFilter(_, _, message)

    if Secret(message)
        or type(message) ~= "string" then

        return false

    end

    local expires =
        suppressed[message:lower()]

    return expires ~= nil
        and GetTime() <= expires

end

local function InstallFilter()

    if filterInstalled then
        return
    end

    local f = ChatFrameUtil
        and ChatFrameUtil.AddMessageEventFilter
        or ChatFrame_AddMessageEventFilter

    if type(f) == "function" then

        filterInstalled = pcall(

            f,

            "CHAT_MSG_SYSTEM",

            ChatFilter

        )

    end

end

-- ================================================================
-- ADDON COMMUNICATION
-- ================================================================

local function Send(target, message, silent)

    target = FullName(target)

    if not registered
        or not target
        or IsPlaceholder(target) then

        return false

    end

    if silent and not filterInstalled then
        return false
    end

    for _, msg in ipairs(
        ErrorMessages(target)
    ) do

        suppressed[msg] =
            silent and (GetTime() + 4)
            or nil

    end

    -- NC SILENT COMMUNICATION V2
    if silent and NC.SilentCommunication then
        NC.SilentCommunication.Track(target, "Availability")
    end

    local ok, result = pcall(

        C_ChatInfo.SendAddonMessage,

        PREFIX,

        message,

        "WHISPER",

        target

    )

    return ok
        and (result == 0 or result == true)

end

-- ================================================================
-- CACHE
-- ================================================================

local function ResetCache()

    cache, pending, nextRequest, lastRequest =
        {}, {}, {}, {}

    nextSend = 0

end

-- ================================================================
-- REQUEST CRAFTER STATUS
-- ================================================================

local function Request(name, manual, force)

    local target = FullName(name)
    local key = Key(target)

    if not key or IsPlaceholder(target) then

        if manual then
            Print("Invalid or placeholder character.")
        end

        return false

    end

    -- Local testing without sending whispers.

    if key == Key(A.GetPlayerName()) then

        if manual then

            Print(
                target ..
                ": " ..
                A.GetLocalStatus() ..
                " (local)"
            )

        end

        return false

    end

    if not registered
        or (not manual and not filterInstalled) then

        if manual then
            Print("Communication unavailable.")
        end

        return false

    end

    local now = GetTime()

    if pending[key] then

        if manual then
            Print("Status check already pending.")
        end

        return false

    end

    if force
        and now - (lastRequest[key] or -10) < 3 then

        return false

    end

    if not manual
        and not force
        and now < (nextRequest[key] or 0) then

        return false

    end

    if manual
        and now - (lastRequest[key] or -10) < 2 then

        Print("Please wait before checking again.")
        return false

    end

    lastRequest[key] = now
    nextRequest[key] = now + REFRESH

    sequence = sequence + 1

    local token =
        tostring(math.floor(now * 1000))
        .. "-"
        .. sequence

    local req = {
        token = token,
        time = now,
        manual = manual
    }

    pending[key] = req

    if not Send(
        target,
        "Q:" .. token,
        not manual
    ) then

        pending[key] = nil
        cache[key] = nil

        nextRequest[key] = now + RETRY

        if manual then

            Print(
                target ..
                ": UNKNOWN (send failed)"
            )

        end

        return true

    end

    if manual then
        Print("Checking " .. target .. "...")
    end

    C_Timer.After(
        TIMEOUT,
        function()

            if pending[key] ~= req then
                return
            end

            pending[key] = nil
            cache[key] = nil

            nextRequest[key] =
                GetTime() + RETRY

            if manual then

                Print(
                    target ..
                    ": UNKNOWN (no response)"
                )

            end

        end
    )

    return true

end

-- ================================================================
-- LOCAL SERVICE STATUS
-- ================================================================

function A.ProbeNotificationContact(name)

    if not registered
        or not filterInstalled then

        return false

    end

    return Request(
        name,
        false,
        true
    )

end

local function TrustedLocal(list)

    local player = Key(A.GetPlayerName())

    for _, name in ipairs(list) do

        if Key(name) == player then
            return LocalStatus()
        end

    end

end

-- ================================================================
-- GET SERVICE AVAILABILITY
-- ================================================================

function A.GetStatus(crafter)

    local list = Contacts(crafter)

    local status = TrustedLocal(list)

    if status then
        return status
    end

    local newest

    for _, name in ipairs(list) do

        local data = cache[Key(name)]

        if data
            and GetTime() - data.time <= TTL
            and (
                not newest
                or data.time > newest.time
            ) then

            newest = data

        end

    end

    return newest
        and newest.status
        or "UNKNOWN"

end

-- ================================================================
-- RECEIVE ADDON MESSAGES
-- ================================================================

local function Receive(
    prefix,
    message,
    channel,
    sender
)

    if Secret(prefix)
        or Secret(message)
        or Secret(channel)
        or Secret(sender) then

        return

    end

    if prefix ~= PREFIX
        or channel ~= "WHISPER"
        or type(message) ~= "string" then

        return

    end

    local key = Key(sender)

    if not key
        or key == Key(A.GetPlayerName()) then

        return

    end

    local now = GetTime()

    -- Customer request.

    local token =
        message:match("^Q:([%d%-]+)$")

    if token and #token <= 40 then

        local status = LocalStatus()

        if not status
            or now - (lastReply[key] or -10) < 3 then

            return

        end

        lastReply[key] = now

        Send(
            sender,
            "A:" .. token .. ":" .. status,
            true
        )

        return

    end

    -- Crafter response.

    local reply, status =
        message:match(
            "^A:([%d%-]+):([A-Z]+)$"
        )

    if not reply
        or not colors[status]
        or status == "UNKNOWN" then

        return

    end

    local req = pending[key]

    if not req
        or req.token ~= reply
        or now - req.time > TIMEOUT then

        return

    end

    pending[key] = nil

    cache[key] = {
        status = status,
        time = now
    }

    nextRequest[key] = now + REFRESH

    if req.manual then

        Print(
            sender .. ": " .. status
        )

    end

end

-- ================================================================
-- CURRENT CRAFTING ORDER
-- ================================================================

local function CurrentOrder()

    local root =
        _G.ProfessionsCustomerOrdersFrame

    local form = root and root.Form

    local panel =
        _G.NewCraftOrderPlusPanel

    if not panel
        or not panel:IsVisible()
        or not form
        or not form:IsVisible()
        or not form.order
        or form.committed then

        return

    end

    local id = tonumber(form.order.spellID)

    local entry =
        id and NC.GetCatalogEntry(id)

    if entry and entry.crafter then

        return panel, id, entry.crafter

    end

end

-- ================================================================
-- STATUS TOOLTIP AND PANEL
-- ================================================================

local function InstallPanel(panel)

    if hookedPanel == panel
        or not panel.CrafterStatus then

        return

    end

    hookedPanel = panel

    local area = CreateFrame(
        "Frame",
        nil,
        panel
    )

    area:SetSize(90, 22)

    area:SetPoint(
        "RIGHT",
        panel.CrafterStatus,
        "RIGHT",
        2,
        0
    )

    area:EnableMouse(true)

    area:SetScript(
        "OnEnter",
        function(self)

            GameTooltip:SetOwner(
                self,
                "ANCHOR_RIGHT"
            )

            GameTooltip:SetText(

                "|cFF" ..
                colors[shownStatus] ..
                shownStatus ..
                "|r"

            )

            GameTooltip:AddLine(
                descriptions[shownStatus],
                1, 1, 1, true
            )

            GameTooltip:Show()

        end
    )

    area:SetScript(
        "OnLeave",
        function()
            GameTooltip:Hide()
        end
    )

    panel:HookScript(
        "OnUpdate",
        function(self)

            if not shownText
                or self.CrafterStatus:GetText()
                    == shownText then

                return

            end

            local active, id =
                CurrentOrder()

            if active == self
                and id == shownRecipe then

                self.CrafterStatus:SetText(
                    shownText
                )

            end

        end
    )

end

-- ================================================================
-- AUTOMATIC REFRESH
-- ================================================================

Tick = function()

    local now = GetTime()

    for msg, expires in pairs(suppressed) do

        if now > expires then
            suppressed[msg] = nil
        end

    end

    for key, data in pairs(cache) do

        if now - data.time > TTL then
            cache[key] = nil
        end

    end

    for key, t in pairs(lastReply) do

        if now - t > RETRY then
            lastReply[key] = nil
        end

    end

    local panel, id, crafter =
        CurrentOrder()

    if not panel then

        shownRecipe = nil
        shownText = nil
        shownStatus = "UNKNOWN"

        return

    end

    InstallPanel(panel)

    shownRecipe = id
    shownStatus = A.GetStatus(crafter)

    shownText =

        "|cFF" ..
        colors[shownStatus] ..
        shownStatus ..
        "|r"

    if panel.CrafterStatus then

        panel.CrafterStatus:SetText(
            shownText
        )

    end

    local list = Contacts(crafter)

    if TrustedLocal(list)
        or not registered
        or not filterInstalled
        or now < nextSend then

        return

    end

    -- Only one active request at a time.

    for _ in pairs(pending) do
        return
    end

    -- Prefer the most recently responding character.

    local active, newest

    for _, name in ipairs(list) do

        local data = cache[Key(name)]

        if data
            and (not newest or data.time > newest) then

            active = name
            newest = data.time

        end

    end

    if active then

        if now < (nextRequest[Key(active)] or 0) then
            return
        end

        if Request(active, false) then

            nextSend = now + 3
            return

        end

    end

    for _, name in ipairs(list) do

        if Request(name, false) then

            nextSend = now + 3
            break

        end

    end

end

-- ================================================================
-- CONTROL CENTER API
-- ================================================================

function A.SetStatus(status)
    if NC.IsPrivateEdition ~= true then return false end

    if not manualStates[status] then
        return false
    end

    local d = DB()

    d.enabled = true
    d.status = status

    Tick()

    return true

end

function A.Disable()

    DB().enabled = false

    ResetCache()
    Tick()

end

function A.SetAutomatic(key, value)
    if NC.IsPrivateEdition ~= true then return end

    if key ~= "autoAFK"
        and key ~= "autoActivity" then

        return

    end

    DB()[key] = value == true

    Tick()

end

-- ================================================================
-- SLASH COMMANDS
-- ================================================================

SLASH_NEWCRAFTSTATUS1 = "/ncstatus"

SlashCmdList.NEWCRAFTSTATUS = function(message)

    local cmd, args =
        (message or ""):match(
            "^%s*(%S*)%s*(.-)%s*$"
        )

    cmd = cmd:lower()

    local d = DB()

    if A.SetStatus(cmd:upper()) then

        Print(
            "Crafter Mode: " ..
            A.GetLocalStatus()
        )

    elseif cmd == "disable" then

        A.Disable()
        Print("Crafter Mode disabled.")

    elseif cmd == "current" then

        Print(
            "Current status: " ..
            (LocalStatus() or "DISABLED")
        )

    elseif cmd == "whoami" then

        Print(
            A.GetPlayerName()
            or "Character unavailable"
        )

    elseif cmd == "check" then

        Request(args, true)

    elseif cmd == "refresh" then

        ResetCache()
        Tick()

        Print("Availability refreshed.")

    elseif cmd == "contact" then

        if args:lower() == "clear" then

            d.contacts = {}

            ResetCache()

            Print("Local contacts cleared.")

        elseif args ~= ""
            and FullName(args)
            and not IsPlaceholder(args) then

            local name = FullName(args)

            for _, old in ipairs(d.contacts) do

                if Key(old) == Key(name) then

                    Print("Contact already added.")
                    return

                end

            end

            if #d.contacts >= 10 then

                Print("Maximum 10 local contacts.")
                return

            end

            d.contacts[#d.contacts + 1] = name

            ResetCache()

            Print(
                "Local test contact added: " ..
                name
            )

        else

            Print(
                "Usage: /ncstatus contact Name-Realm | clear"
            )

        end

    else

        Print(
            "/ncstatus online | busy | away | offline | disable"
        )

        Print("/ncstatus current | whoami | refresh")
        Print("/ncstatus check Name-Realm")
        Print("/ncstatus contact Name-Realm | clear")

        Print(

            "Silent Mode: " ..

            (
                filterInstalled
                and "ACTIVE"
                or "UNAVAILABLE"
            )

        )

        Print(
            "Local contacts: " ..
            table.concat(d.contacts, ", ")
        )

    end

    Tick()

end

-- ================================================================
-- EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("CHAT_MSG_ADDON")

events:SetScript(
    "OnEvent",
    function(_, event, ...)

        if event == "PLAYER_LOGIN" then

            DB()
            InstallFilter()

            local ok, result = pcall(

                C_ChatInfo.RegisterAddonMessagePrefix,

                PREFIX

            )

            registered = ok and (

                result == 0
                or result == 1
                or result == true

            )

            if not registered then

                Print(
                    "Availability communication unavailable."
                )

            end

            if not filterInstalled then

                Print(
                    "Silent filter unavailable. Automatic remote checks disabled."
                )

            end

            C_Timer.NewTicker(
                1,
                Tick
            )

        elseif event == "CHAT_MSG_ADDON" then

            Receive(...)

        end

    end
)
