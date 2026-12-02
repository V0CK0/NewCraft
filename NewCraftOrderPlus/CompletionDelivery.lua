local _, NC = ...

local D = {}
NC.CompletionDelivery = D

local PREFIX = "NCComplete2"
local MAXAGE = 90 * 86400

local registered = false
local nextPoll = 0
local cursor = 0
local lastRouteKey = ""
local muted = {}

D.status = "Waiting for login"
D.maxAge = MAXAGE

function D.Safe(fn, ...)

    if type(fn) ~= "function" then return nil end

    local ok, v = pcall(fn, ...)

    if ok and not (issecretvalue and issecretvalue(v)) then
        return v
    end

end

function D.Num(v)

    if issecretvalue and issecretvalue(v) then return nil end

    v = tonumber(v)

    if v and v >= 0
        and v <= 9007199254740991
        and v % 1 == 0 then

        return v

    end

end

function D.ID(v)

    local n = D.Num(v)

    return n and n > 0
        and string.format("%.0f", n)
        or nil

end

function D.GUID(v)

    if issecretvalue and issecretvalue(v) then return nil end

    return type(v) == "string"
        and v:match("^Player%-%d+%-%x+$")
        and v or nil

end

function D.Full(v)

    if issecretvalue and issecretvalue(v) then return nil end

    if type(v) ~= "string" then return nil end

    v = v:gsub("%s+", "")

    if #v == 0 or #v > 100 or v:find("[|:%c]") then
        return nil
    end

    if not v:find("-", 1, true) then
        v = v .. "-" .. GetNormalizedRealmName()
    end

    return v:match("^[^-]+%-.+$") and v or nil

end

function D.Key(v)

    v = D.Full(v)

    return v
        and v:gsub("'", ""):gsub("’", ""):lower()
        or nil

end

function D.Rows()

    local h = NewCraftOrderPlusDB
        and NewCraftOrderPlusDB.orderHistory90

    return h and type(h.records) == "table"
        and h.records or {}

end

function D.Active(r)

    return r.status == "Pending"
        or r.status == "Submitted"
        or r.status == "In progress"
        or r.status == "Unverified"

end

-- ================================================================
-- TRANSPORT
-- ================================================================

function D.Send(target, msg)

    target = D.Full(target)

    if not registered or not target or #msg > 240 then
        return false
    end

    if D.Safe(C_ChatInfo.InChatMessagingLockdown) then
        return false
    end

    if type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" then

        for _, n in ipairs({
            target,
            target:match("^[^-]+"),
            target:gsub("'", "")
        }) do

            local ok, s = pcall(
                string.format,
                ERR_CHAT_PLAYER_NOT_FOUND_S,
                n
            )

            if ok then
                muted[s:lower()] = GetTime() + 4
            end

        end

    end

    -- NC SILENT COMMUNICATION V2
    if true and NC.SilentCommunication then
        NC.SilentCommunication.Track(target, "CompletionDelivery")
    end

    local result = D.Safe(
        C_ChatInfo.SendAddonMessage,
        PREFIX,
        msg,
        "WHISPER",
        target
    )

    return result == true or result == 0

end

-- ================================================================
-- TRUSTED CONTACTS
-- ================================================================

local function Contacts()

    local list, seen = {}, {}

    local function Add(t)

        if type(t) ~= "table" then return end

        for _, n in ipairs(t) do

            local k = D.Key(n)

            if k and not seen[k] then
                seen[k] = true
                list[#list+1] = n
            end

        end

    end

    Add(D.Safe(NC.GetCatalogContacts))
    Add(D.Safe(NC.Availability.GetNotificationContacts))

    return list

end

local function Trusted(sender, origin)

    if not D.Key(sender) or not D.Key(origin) then
        return false
    end

    if D.Key(sender) == D.Key(origin) then
        return true
    end

    for _, v in ipairs(Contacts()) do

        if D.Key(v) == D.Key(sender) then
            return true
        end

    end

    return false

end

-- ================================================================
-- CUSTOMER ORDER MATCHING
-- ================================================================

function D.Match(rows, guid, sender, p, now)

    if not guid or not Trusted(sender, p.crafter) then
        return nil, "Untrusted sender"
    end

    if p.guid ~= "-" and p.guid ~= guid then
        return nil, "Wrong recipient"
    end

    if not p.time
        or p.time < now - MAXAGE
        or p.time > now + 10 then

        return nil, "Invalid completion time"

    end

    local exact, candidates = {}, {}

    for _, r in ipairs(rows) do

        if r.characterGUID == guid then

            local id = D.ID(r.orderID)
            local receipt = D.ID(r.ncDeliveryID)

            if id == p.id or receipt == p.id then

                exact[#exact+1] = r

            elseif not id
                and not receipt
                and not r.ambiguous
                and D.Active(r)
                and p.guid == guid
                and not (r.baseline and r.baseline[p.id])
                and D.Key(r.target) == D.Key(p.crafter)
                and D.Key(r.crafter) == D.Key(p.crafter)
                and r.recipeID == p.recipe
                and r.abilityID == p.ability
                and r.recraft == p.recraft
                and r.commission == p.commission
                and D.Num(r.nativeEnd)
                and math.abs(r.nativeEnd - p.expiry) <= 90
                and D.Num(r.created)
                and r.created <= p.time + 2 then

                candidates[#candidates+1] = r

            end

        end

    end

    local r

    if #exact > 0 then

        if #exact ~= 1 then
            return nil, "Ambiguous native ID"
        end

        r = exact[1]

    else

        if #candidates ~= 1 then
            return nil, "No unique pending order"
        end

        r = candidates[1]

    end

    if (D.ID(r.orderID) and D.ID(r.orderID) ~= p.id)
        or (D.ID(r.ncDeliveryID) and D.ID(r.ncDeliveryID) ~= p.id)
        or D.Key(r.target) ~= D.Key(p.crafter)
        or D.Key(r.crafter) ~= D.Key(p.crafter)
        or r.recipeID ~= p.recipe
        or r.abilityID ~= p.ability
        or r.recraft ~= p.recraft
        or r.commission ~= p.commission
        or not D.Num(r.created)
        or r.created > p.time + 2 then

        return nil, "Order details mismatch"

    end

    if p.guid == "-"
        and D.Key(sender) ~= D.Key(p.crafter) then

        return nil, "Relay requires customer GUID"

    end

    if not D.Active(r) and r.status ~= "Completed" then
        return nil, "Order terminal"
    end

    return r, "Matched"

end

-- ================================================================
-- RECEIVE COMPLETION
-- ================================================================

local function Receive(sender, msg)

    local guid = D.GUID(UnitGUID("player"))

    local id, recipe, ability, recraft,
        commission, expiry, customer, stamp, crafter =
        msg:match(
            "^D:(%d+):(%d+):(%d+):([01]):(%d+):(%d+):([%w%-]+):(%d+):([^:%c]+)$"
        )

    if id then

        local p = {
            id = D.ID(id),
            recipe = D.Num(recipe),
            ability = D.Num(ability),
            recraft = recraft == "1",
            commission = D.Num(commission),
            expiry = D.Num(expiry),
            guid = customer,
            time = D.Num(stamp),
            crafter = D.Full(crafter)
        }

        if not p.id
            or not p.recipe
            or not p.ability
            or not p.commission
            or not p.expiry
            or not p.crafter then

            return

        end

        local r, reason = D.Match(
            D.Rows(),
            guid,
            sender,
            p,
            GetServerTime()
        )

        if not r then

            D.status = reason

            return

        end

        -- Store the delivery receipt independently of native history.
        -- Never change completion statistics here.

        if not r.ncDeliveryID then

            r.ncDeliveryID = p.id
            r.ncDeliveryReportedAt = p.time

            if D.Active(r) then
                r.ncDeliveryPending = true
            end

        end

        D.status = "Completion matched: " .. p.id

        D.Send(sender, "A:" .. p.id .. ":" .. guid)

        return

    end

    if D.PrivateReceive then
        D.PrivateReceive(sender, msg)
    end

end

-- ================================================================
-- AUTOMATIC LOGIN SYNCHRONIZATION
-- ================================================================

-- NC_DELIVERY_POLL_V2

local PRIORITY_CONTACT = "Azeritesmage-Drak'thul"

local FAST_INTERVAL = 5
local NORMAL_INTERVAL = 25

local FIRST_SWEEP_PAUSE = 15
local NORMAL_SWEEP_PAUSE = 30

local fastSweep = true

D.pollRequests = 0
D.pollInfo = "Waiting for login"
D.lastQuery = "None"

local function Poll()

    local guid = D.GUID(UnitGUID("player"))

    if not guid then

        D.pollInfo = "Waiting for player identity"

        return

    end

    -- Display any received completion receipts.

    if NC.OrderHistory
        and NC.OrderHistory.ShowDeliveredCompletions then

        NC.OrderHistory.ShowDeliveredCompletions()

    end

    if GetTime() < nextPoll then return end

    local targets, seen = {}, {}
    local active = 0

    local player = D.Key(
        D.Safe(
            NC.Availability
            and NC.Availability.GetPlayerName
        )
    )

    if not player then

        player = D.Key(UnitName("player"))

    end

    local function Add(n)

        local k = D.Key(n)

        if k
            and not seen[k]
            and k ~= player then

            seen[k] = true

            targets[#targets+1] = D.Full(n)

        end

    end

    local pending = {}

    for _, r in ipairs(D.Rows()) do

        if r.characterGUID == guid
            and D.Active(r)
            and not r.ncDeliveryID
            and D.Num(r.created)
            and GetServerTime() - r.created <= MAXAGE then

            active = active + 1

            pending[#pending+1] = r

        end

    end

    -- No outstanding delivery requests required.

    if active == 0 then

        cursor = 0
        lastRouteKey = ""
        fastSweep = true
        nextPoll = 0

        D.pollInfo = "No pending delivery requests"

        return

    end

    -- Always try the primary notification contact first.

    Add(PRIORITY_CONTACT)

    -- Next, contact the actual crafter of each order.

    for _, r in ipairs(pending) do

        Add(r.target)

    end

    -- Finally, use the remaining trusted relay contacts.

    for _, n in ipairs(Contacts()) do

        Add(n)

    end

    if #targets == 0 then

        D.pollInfo = "No available contact routes"

        nextPoll = GetTime() + NORMAL_INTERVAL

        return

    end

    local routeKey = table.concat(targets, "|")

    -- Restart the priority sweep whenever pending routes change.

    if routeKey ~= lastRouteKey then

        cursor = 0
        lastRouteKey = routeKey
        fastSweep = true

    end

    cursor = cursor % #targets + 1

    local target = targets[cursor]

    local now = GetTime()

    -- Do not send while addon messaging is restricted.

    if D.Safe(C_ChatInfo.InChatMessagingLockdown) then

        cursor = cursor - 1

        D.pollInfo = "Messaging temporarily restricted"

        nextPoll = now + FAST_INTERVAL

        return

    end

    -- Same synchronization request as the successful manual test.

    local submitted = D.Send(
        target,
        "Q:" .. guid
    )

    D.pollRequests = D.pollRequests + 1

    D.lastQuery =
        target
        .. " | "
        .. (
            submitted
            and "Submitted"
            or "Submission not confirmed"
        )

    D.pollInfo =
        tostring(active)
        .. " pending | Contact "
        .. cursor
        .. "/"
        .. #targets
        .. " | "
        .. (
            fastSweep
            and "Fast sync"
            or "Background sync"
        )

    -- First sweep is fast. Later sweeps use slower retries.

    if cursor >= #targets then

        local pause =
            fastSweep
            and FIRST_SWEEP_PAUSE
            or NORMAL_SWEEP_PAUSE

        cursor = 0
        fastSweep = false

        nextPoll = now + pause

    else

        nextPoll = now + (
            fastSweep
            and FAST_INTERVAL
            or NORMAL_INTERVAL
        )

    end

end

-- ================================================================
-- EVENTS
-- ================================================================

local f = CreateFrame("Frame")

f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("CHAT_MSG_ADDON")

f:SetScript("OnEvent", function(_, event, prefix, msg, channel, sender)

    if event == "PLAYER_LOGIN" then

        local result = D.Safe(
            C_ChatInfo.RegisterAddonMessagePrefix,
            PREFIX
        )

        registered = result == true
            or result == 0
            or D.Safe(
                C_ChatInfo.IsAddonMessagePrefixRegistered,
                PREFIX
            ) == true

        D.status = registered
            and "Registered"
            or "Prefix registration failed"

        local filter = ChatFrameUtil
            and ChatFrameUtil.AddMessageEventFilter
            or ChatFrame_AddMessageEventFilter

        if type(filter) == "function" then

            pcall(filter, "CHAT_MSG_SYSTEM", function(_, _, text)

                return type(text) == "string"
                    and not (issecretvalue and issecretvalue(text))
                    and muted[text:lower()] ~= nil
                    and muted[text:lower()] >= GetTime()

            end)

        end

        C_Timer.NewTicker(2, function()

            for k, t in pairs(muted) do
                if t < GetTime() then muted[k] = nil end
            end

            local ok, err = pcall(Poll)

            if not ok then
                D.status = "Poll error: " .. tostring(err)
            end

        end)

    else

        if issecretvalue and (
            issecretvalue(prefix)
            or issecretvalue(msg)
            or issecretvalue(channel)
            or issecretvalue(sender)
        ) then return end

        if prefix ~= PREFIX
            or channel ~= "WHISPER"
            or type(msg) ~= "string"
            or #msg > 240
            or not D.Full(sender) then

            return

        end

        local ok, err = pcall(Receive, sender, msg)

        if not ok then
            D.status = "Receive error: " .. tostring(err)
        end

    end

end)

-- ================================================================
-- READ-ONLY DELIVERY DIAGNOSTICS
-- ================================================================

SLASH_NEWCRAFTDELIVERY1 = "/ncdelivery"

SlashCmdList.NEWCRAFTDELIVERY = function()

    print(
        "|cFFF1C40F[NewCraft+]|r Delivery: "
        .. D.status
        .. " | Registered: "
        .. tostring(registered)
    )

    print(
        "|cFFF1C40F[NewCraft+]|r AutoSync: "
        .. tostring(D.pollInfo)
    )

    print(
        "|cFFF1C40F[NewCraft+]|r Requests: "
        .. tostring(D.pollRequests)
        .. " | Last query: "
        .. tostring(D.lastQuery)
    )

    if D.PrivateStatus then
        D.PrivateStatus()
    end

end