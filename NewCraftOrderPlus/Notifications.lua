
local ADDON_NAME, NC = ...


NC.Notifications = {}

local N, A = NC.Notifications, NC.Availability

local PREFIX = "NCOrderNotify1"
local STATUS_PREFIX = "NCOrderPlusV1"

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local GRAY = "|cFF999999"
local RED = "|cFFFF6666"
local END = "|r"

local registered, silent, installed = false, false, false
local pendingOrder, serial = nil, 0

local peers, waiting, seen, lastSender, muted = {}, {}, {}, {}, {}

local lastIncoming = -10

local panel, popup, adminButton, index = nil, nil, nil, 1

local Refresh, Open, ShowPopup

-- ================================================================
-- CHAT
-- ================================================================

local function Print(s)

    print(
        GOLD ..
        "[NewCraft+]" ..
        END ..
        " " ..
        s
    )

end

-- ================================================================
-- SAFE API
-- ================================================================

local function Secret(v)

    return type(issecretvalue) == "function"
        and issecretvalue(v)

end

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, value = pcall(fn, ...)

    if ok and not Secret(value) then
        return value
    end

end

-- ================================================================
-- DATABASE
-- ================================================================

local function DB()

    A.GetSettings()

    if type(NewCraftOrderPlusDB.notifications) ~= "table" then

        NewCraftOrderPlusDB.notifications = {}

    end

    local d = NewCraftOrderPlusDB.notifications

    for _, k in ipairs({
        "enabled",
        "sound",
        "popup",
        "alts",
        "save"
    }) do

        if type(d[k]) ~= "boolean" then
            d[k] = true
        end

    end

    if type(d.history) ~= "table" then
        d.history = {}
    end

    return d

end

-- ================================================================
-- CHARACTER NAMES
-- ================================================================

local function FullName(name)

    if Secret(name)
        or type(name) ~= "string" then

        return nil

    end

    name = name:gsub("%s+", "")

    if #name == 0
        or #name > 100
        or name:find("[|:%c]") then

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

-- ================================================================
-- UNIQUE NOTIFICATION ID
-- ================================================================

local function NewID()

    serial = serial + 1

    return string.format(
        "%d-%d-%d",
        GetServerTime(),
        math.floor(GetTime() * 1000),
        serial
    )

end

-- ================================================================
-- FORMAT MONEY
-- ================================================================

local function Money(copper)

    if NC.Shopping
        and NC.Shopping.FormatMoney then

        return NC.Shopping.FormatMoney(copper)

    end

    return string.format(
        "%.2f G",
        copper / 10000
    )

end

-- ================================================================
-- ORDER DURATION
-- ================================================================

local function Duration(n)

    local labels = {

        [0] = PROFESSIONS_LISTING_DURATION_ONE
            or "Short",

        [1] = PROFESSIONS_LISTING_DURATION_TWO
            or "Medium",

        [2] = PROFESSIONS_LISTING_DURATION_THREE
            or "Long"

    }

    return labels[n] or "Unknown"

end

-- ================================================================
-- TRUSTED NEWCRAFT CONTACTS
-- ================================================================

local function Trusted(name, crafter)

    local key = Key(name)

    if not key then
        return false
    end

    if key == Key(crafter) then
        return true
    end

    local contacts = {}

    if type(A.GetNotificationContacts) == "function" then

        contacts =
            A.GetNotificationContacts(crafter)

    else

        contacts =
            A.GetSettings().contacts or {}

    end

    for _, contact in ipairs(contacts) do

        if key == Key(contact) then
            return true
        end

    end

    return false

end

-- ================================================================
-- FIND AVAILABLE CRAFTER / ALT
-- ================================================================

local function SelectRoute(crafter)

    local best, newest

    local selfKey =
        Key(A.GetPlayerName())

    for key, peer in pairs(peers) do

        if key ~= selfKey
            and Trusted(peer.name, crafter)
            and GetTime() - peer.time <= 45 then

            -- Prefer the assigned crafter.

            if key == Key(crafter) then
                return peer.name
            end

            -- Otherwise use a recently responding alt.

            if not newest
                or peer.time > newest then

                best = peer.name
                newest = peer.time

            end

        end

    end

    return best

end

-- ================================================================
-- SILENT MODE
-- ================================================================

local function Filter(_, _, msg)

    if Secret(msg)
        or type(msg) ~= "string" then

        return false

    end

    local expires =
        muted[msg:lower()]

    return expires ~= nil
        and expires >= GetTime()

end

-- ================================================================
-- SEND ADDON MESSAGE
-- ================================================================

local function Send(target, message, automatic)

    if not registered
        or not FullName(target)
        or #message > 240 then

        return false

    end

    if automatic and not silent then
        return false
    end

    if Safe(
        C_ChatInfo.InChatMessagingLockdown
    ) then

        return false

    end

    local template =
        ERR_CHAT_PLAYER_NOT_FOUND_S

    if automatic
        and type(template) == "string" then

        for _, name in ipairs({

            target,

            target:match("^[^-]+"),

            (target:gsub("'", ""))

        }) do

            local text = Safe(
                string.format,
                template,
                name
            )

            if text then

                muted[text:lower()] =
                    GetTime() + 4

            end

        end

    end

    -- NC SILENT COMMUNICATION V2
    if automatic and NC.SilentCommunication then
        NC.SilentCommunication.Track(target, "Notifications")
    end

    local result = Safe(

        C_ChatInfo.SendAddonMessage,

        PREFIX,

        message,

        "WHISPER",

        target

    )

    return result == true
        or result == 0

end

-- ================================================================
-- DELIVER NOTIFICATION
-- ================================================================

-- COMPLETION UI FIX 173

N.CompletionStatus = "No completion messages yet"

function N.SendCompletion(record)

    if NC.IsPrivateEdition ~= true then
        return false
    end

    local V = NC.VisualIdentity

    if not V or Safe(V.IsCrafter) ~= true then
        return false
    end

    local target = FullName(record.customer)

    if not target then

        N.CompletionStatus = "Invalid customer contact"

        return false

    end

    local payload = string.format(

        "DONE:%s:%.0f:%.0f:%d:%.0f:%.0f:%s:%.0f",

        record.id,

        record.recipe,

        record.ability,

        record.recraft and 1 or 0,

        record.commission,

        record.expiration,

        record.customerGUID or "-",

        GetServerTime()

    )

    local sent = Send(

        target,

        payload,

        true

    )

    if sent then

        N.CompletionStatus =

            "Completion message submitted to " ..

            target ..

            " (delivery not confirmed)"

    else

        N.CompletionStatus =

            "Completion message could not be sent"

    end

    return sent

end

SLASH_NEWCRAFTCOMPLETION1731 =
    "/nccompletion"

SlashCmdList.NEWCRAFTCOMPLETION173 =
    function()

        Print(

            "Completion: " ..

            tostring(N.CompletionStatus)

        )

    end

local function Deliver(record, route, automatic)

    if not route then

        Print(
            GRAY ..
            "Order placed; no reachable notification contact." ..
            END
        )

        return

    end

    local msg = table.concat({

        record.test and "T" or "N",

        record.id,

        record.recipe,

        record.recraft and 1 or 0,

        record.tip,

        record.duration,

        record.crafter

    }, ":")

    if not Send(route, msg, automatic) then

        Print(
            GRAY ..
            "Notification not sent." ..
            END
        )

        return

    end

    local req = {

        key = Key(route),

        test = record.test

    }

    waiting[record.id] = req

    -- Wait for delivery confirmation.
    -- No repeated automatic sending.

    C_Timer.After(
        10,
        function()

            if waiting[record.id] == req then

                waiting[record.id] = nil

                Print(
                    GRAY ..
                    "Notification delivery not confirmed." ..
                    END
                )

            end

        end
    )

end

-- ================================================================
-- CAPTURE ACTUAL BLIZZARD ORDER
-- ================================================================

-- ================================================================
-- NOTIFICATION ROUTING FIX 164
--
-- Discover a reachable official contact when the existing
-- availability cache does not contain a valid route.
--
-- No permanent ticker.
-- No repeated order notification sending.
-- ================================================================

local function RouteAndDeliver(record)

    local route =
        SelectRoute(record.crafter)

    if route then

        Deliver(record, route, true)

        return

    end

    if type(A.GetNotificationContacts) ~= "function"
        or type(A.ProbeNotificationContact) ~= "function"
        or not A.IsRegistered()
        or not A.IsSilent() then

        Deliver(record, nil, true)

        return

    end

    local contacts =
        A.GetNotificationContacts(record.crafter)

    local selfKey =
        Key(A.GetPlayerName())

    local index = 0
    local finished = false

    local function Complete(target)

        if finished then
            return
        end

        finished = true

        Deliver(record, target, true)

    end

    local NextContact

    NextContact = function()

        if finished then
            return
        end

        local available =
            SelectRoute(record.crafter)

        if available then

            Complete(available)

            return

        end

        local contact

        repeat

            index = index + 1

            contact = contacts[index]

            if not contact then

                Complete(nil)

                return

            end

        until Key(contact) ~= selfKey

        A.ProbeNotificationContact(contact)

        local deadline =
            GetTime() + 9

        local function WaitForResponse()

            if finished then
                return
            end

            local target =
                SelectRoute(record.crafter)

            if target then

                Complete(target)

                return

            end

            if GetTime() >= deadline then

                NextContact()

                return

            end

            C_Timer.After(
                1,
                WaitForResponse
            )

        end

        C_Timer.After(
            1,
            WaitForResponse
        )

    end

    NextContact()

end

local function Capture(info)

    pendingOrder = nil

    if Secret(info)
        or type(info) ~= "table" then

        return

    end

    local root =
        _G.ProfessionsCustomerOrdersFrame

    local form =
        root and root.Form

    if not form
        or not form:IsVisible()
        or not form.order
        or form.committed then

        return

    end

    -- Personal orders only.

    if info.orderType ~=
        Enum.CraftingOrderType.Personal then

        return

    end

    if info.skillLineAbilityID ~=
        form.order.skillLineAbilityID then

        return

    end

    local recipe =
        tonumber(form.order.spellID)

    local entry, isTest =
        NC.GetCatalogEntry(recipe)

    -- Never send real notifications for local test entries.

    if not entry or isTest then
        return
    end

    local target =
        FullName(info.orderTarget)

    if not target
        or Key(target) ~= Key(entry.crafter) then

        return

    end

    local tip =
        tonumber(info.tipAmount)

    local duration =
        tonumber(info.orderDuration)

    if not tip
        or tip < 0
        or tip > 99999999999
        or tip % 1 ~= 0 then

        return

    end

    if duration ~= 0
        and duration ~= 1
        and duration ~= 2 then

        return

    end

    pendingOrder = {

        id = NewID(),

        recipe = recipe,

        crafter = target,

        tip = tip,

        duration = duration,

        recraft = form.order.isRecraft == true,

        time = GetTime()

    }

end

-- ================================================================
-- WAIT FOR SUCCESSFUL ORDER PLACEMENT
-- ================================================================

local function OnPlacement(result)

    local record = pendingOrder

    pendingOrder = nil

    if not record
        or GetTime() - record.time > 60
        or Secret(result) then

        return

    end

    -- Only notify after Blizzard confirms success.

    if result ~= Enum.CraftingOrderResult.Ok then
        return
    end

    RouteAndDeliver(record)

end

-- ================================================================
-- SAVE INCOMING NOTIFICATION
-- ================================================================

local function SaveIncoming(record)

    local d = DB()

    -- NEWCRAFT_STANDALONE_COUNTER_V1

    if NC.IsPrivateEdition == true
        and NC.CrafterOrderCounter
        and type(NC.CrafterOrderCounter.OnIncoming) == "function" then

        pcall(
            NC.CrafterOrderCounter.OnIncoming,
            record
        )

    end


    if d.save then

        table.insert(
            d.history,
            1,
            record
        )

        while #d.history > 100 do

            table.remove(d.history)

        end

    end

    index = 1

    if d.popup then

        ShowPopup(record)

    end

    if d.sound then

        if NC.CrafterImprovements then

            NC.CrafterImprovements.PlayIncomingSound()

        elseif SOUNDKIT then

            Safe(
                PlaySound,
                SOUNDKIT.READY_CHECK or 8960,
                "Master"
            )

        end

    end

    if Refresh then
        Refresh()
    end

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

    if channel ~= "WHISPER"
        or type(message) ~= "string" then

        return

    end

    local name = FullName(sender)
    local key = Key(name)

    if not key then
        return
    end

    -- ============================================================
    -- OBSERVE SMART AVAILABILITY RESPONSES
    -- ============================================================

    if prefix == STATUS_PREFIX then

        local status = message:match(
            "^A:[%d%-]+:([A-Z]+)$"
        )

        if status
            and A.Colors[status]
            and status ~= "UNKNOWN" then

            local root =
                _G.ProfessionsCustomerOrdersFrame

            local form =
                root and root.Form

            local entry =
                form
                and form.order
                and NC.GetCatalogEntry(form.order.spellID)

            if Trusted(
                name,
                entry and entry.crafter
            ) then

                peers[key] = {

                    name = name,

                    time = GetTime()

                }

            end

        end

        return

    end

    -- ============================================================
    -- NOTIFICATION PREFIX
    -- ============================================================

    if prefix ~= PREFIX
        or #message > 240 then

        return

    end

    -- ============================================================
    -- DELIVERY CONFIRMATION
    -- ============================================================

    local doneID, doneRecipe, doneAbility,

        doneRecraft, doneCommission,

        doneExpiration, doneGUID, doneTime = message:match(

        "^DONE:(%d+):(%d+):(%d+):([01]):(%d+):(%d+):([%w%-]+):(%d+)$"

    )

    if doneID then

        local H = NC.OrderHistory

        if not H
            or type(H.ReceiveCrafterCompletion) ~= "function" then

            N.CompletionStatus =
                "Customer completion handler unavailable"

            return

        end

        local ok, accepted, reason = pcall(

            H.ReceiveCrafterCompletion,

            name,

            doneID,

            tonumber(doneRecipe),

            tonumber(doneAbility),

            doneRecraft == "1",

            tonumber(doneCommission),

            tonumber(doneExpiration),

            doneGUID,

            tonumber(doneTime)

        )

        if ok then

            N.CompletionStatus =

                tostring(reason or accepted)

        else

            N.CompletionStatus =

                "Completion handler error: " ..

                tostring(accepted)

        end

        return

    end

    local ack = message:match(
        "^ACK:([%d%-]+)$"
    )

    if ack then

        local req = waiting[ack]

        if req and req.key == key then

            waiting[ack] = nil

            Print(
                GREEN ..
                "Notification received by " ..
                name ..
                "." ..
                END
            )

        end

        return

    end

    -- ============================================================
    -- RECEIVE ORDER NOTIFICATION
    -- ============================================================


    if NC.IsPrivateEdition ~= true then return end
    local d = DB()

    if not d.enabled
        or not A.GetSettings().enabled then

        return

    end

    local kind, id, recipe, recraft, tip, duration, target =
        message:match(
            "^([NT]):([%d%-]+):(%d+):([01]):(%d+):([012]):([^:]+)$"
        )

    if not kind or #id > 48 then
        return
    end

    recipe = tonumber(recipe)
    tip = tonumber(tip)
    duration = tonumber(duration)

    target = FullName(target)

    if not target
        or not recipe
        or recipe < 1
        or recipe > 100000000
        or not tip
        or tip > 99999999999 then

        return

    end

    local test =
        kind == "T"

    local entry, isTest =
        NC.GetCatalogEntry(recipe)

    local selfName =
        A.GetPlayerName()

    -- Other-character notifications require
    -- a registered local contact.

    if Key(target) ~= Key(selfName) then

        if not d.alts
            or not Trusted(selfName, nil) then

            return

        end

    end

    if not test
        and (

            not entry

            or isTest

            or Key(entry.crafter) ~= Key(target)

        ) then

        return

    end

    -- ============================================================
    -- DUPLICATE PROTECTION
    -- ============================================================

    local unique =
        key .. ":" .. id

    if seen[unique] then
        return
    end

    for _, old in ipairs(d.history) do

        if old.id == id
            and Key(old.customer) == key then

            return

        end

    end

    -- ============================================================
    -- ANTI-SPAM
    -- ============================================================

    local now = GetTime()

    if now - (lastSender[key] or -10) < 2
        or now - lastIncoming < 0.5 then

        return

    end

    lastSender[key] = now
    lastIncoming = now
    seen[unique] = now

    -- ============================================================
    -- CREATE INCOMING NOTIFICATION
    -- ============================================================

    local record = {

        id = id,

        recipe = recipe,

        recraft = recraft == "1",

        tip = tip,

        duration = duration,

        crafter = target,

        customer = name,

        test = test,

        time = GetServerTime(),

        name = test
            and "Adherent's Silken Shroud"
            or entry.name,

        profession = test
            and "Tailoring"
            or entry.profession

    }

    SaveIncoming(record)

    Send(
        name,
        "ACK:" .. id,
        true
    )

end

-- ================================================================
-- UI BACKDROP
-- ================================================================

local function Backdrop(f, r, g, b)

    f:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    f:SetBackdropColor(
        r, g, b, 0.98
    )

    f:SetBackdropBorderColor(
        0.945,
        0.769,
        0.059,
        1
    )

end

-- ================================================================
-- UI TEXT
-- ================================================================

local function Text(
    p,
    font,
    x,
    y,
    value,
    width
)

    local t = p:CreateFontString(
        nil,
        "OVERLAY",
        font
    )

    t:SetPoint(
        "TOPLEFT",
        p,
        "TOPLEFT",
        x,
        -y
    )

    t:SetJustifyH("LEFT")

    if width then
        t:SetWidth(width)
    end

    t:SetText(value or "")

    return t

end

-- ================================================================
-- UI SEPARATOR
-- ================================================================

local function Line(p, y)

    local l = p:CreateTexture(
        nil,
        "ARTWORK"
    )

    l:SetPoint(
        "TOPLEFT",
        p,
        "TOPLEFT",
        14,
        -y
    )

    l:SetPoint(
        "TOPRIGHT",
        p,
        "TOPRIGHT",
        -14,
        -y
    )

    l:SetHeight(1)

    l:SetColorTexture(
        0.40,
        0.33,
        0.10,
        1
    )

end

-- ================================================================
-- NEWCRAFT BUTTON
-- ================================================================

local function Button(
    p,
    label,
    x,
    y,
    w,
    h,
    fn
)

    local b = CreateFrame(

        "Button",

        nil,

        p,

        "BackdropTemplate"

    )

    b:SetSize(w, h)

    b:SetPoint(
        "TOPLEFT",
        p,
        "TOPLEFT",
        x,
        -y
    )

    Backdrop(
        b,
        0.16,
        0.13,
        0.055
    )

    b.Text = b:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )

    b.Text:SetPoint("CENTER")

    b.Text:SetText(label)

    b.Text:SetTextColor(
        1,
        0.84,
        0.18
    )

    b:SetScript(
        "OnClick",
        fn
    )

    b:SetScript(
        "OnEnter",
        function(self)

            self:SetBackdropColor(
                0.26,
                0.21,
                0.08,
                1
            )

        end
    )

    b:SetScript(
        "OnLeave",
        function(self)

            self:SetBackdropColor(
                0.16,
                0.13,
                0.055,
                1
            )

        end
    )

    return b

end

-- ================================================================
-- CREATE MOVABLE WINDOW
-- ================================================================

local function Window(
    name,
    width,
    height,
    title,
    y
)

    local f = CreateFrame(

        "Frame",

        name,

        UIParent,

        "BackdropTemplate"

    )

    f:SetSize(
        width,
        height
    )

    f:SetPoint(
        "CENTER",
        UIParent,
        "CENTER",
        0,
        y or 0
    )

    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)

    Backdrop(
        f,
        0.045,
        0.045,
        0.055
    )

    local header = CreateFrame(
        "Frame",
        nil,
        f
    )

    header:SetPoint("TOPLEFT")

    header:SetSize(
        width - 34,
        42
    )

    header:EnableMouse(true)

    header:RegisterForDrag(
        "LeftButton"
    )

    header:SetScript(
        "OnDragStart",
        function()

            f:StartMoving()

        end
    )

    header:SetScript(
        "OnDragStop",
        function()

            f:StopMovingOrSizing()

        end
    )

    f.Title = Text(

        header,

        "GameFontNormalLarge",

        14,

        14,

        title,

        width - 48

    )

    local close = CreateFrame(

        "Button",

        nil,

        f,

        "UIPanelCloseButton"

    )

    close:SetPoint(
        "TOPRIGHT",
        f,
        "TOPRIGHT",
        -3,
        -3
    )

    close:SetScript(
        "OnClick",
        function()

            f:Hide()

        end
    )

    Line(f, 43)

    f:Hide()

    return f

end

-- ================================================================
-- FORMAT NOTIFICATION DETAILS
-- ================================================================

local function Details(r)

    if not r then

        return GRAY ..
            "No saved notifications." ..
            END

    end

    local price =
        NC.GetCatalogEntry(r.recipe)

    local expected =
        price
        and NC.GetDiscountedPrice(
            price,
            r.recraft
        )

    local discount =

        not r.test
        and expected == r.tip

        and GREEN ..
            "NewCraft+ price matches catalog" ..
            END

        or GRAY ..

            (
                r.test
                and "Test only - no order placed"
                or "Verify in Crafting Orders"
            )

            .. END

    return

        (
            r.test
            and GOLD .. "TEST - " .. END
            or ""
        )

        .. "|cFFA335EE"

        .. (
            r.name
            or ("Recipe " .. r.recipe)
        )

        .. END

        .. "\n"

        .. (r.profession or "Crafting")

        .. " - "

        .. (
            r.recraft
            and "Recraft"
            or "New Craft"
        )

        .. "\n\nCustomer: "

        .. r.customer

        .. "\nCrafter: "

        .. r.crafter

        .. "\nCommission: "

        .. GOLD

        .. Money(r.tip)

        .. END

        .. "\nDuration: "

        .. Duration(r.duration)

        .. "\n\n"

        .. discount

end

-- ================================================================
-- SHOW NOTIFICATION POPUP
-- ================================================================

ShowPopup = function(record)

    if not popup then

        popup = Window(

            "NewCraftNotificationPopup",

            360,

            260,

            "New personal order",

            180

        )

        popup.Body = Text(

            popup,

            "GameFontHighlight",

            14,

            54,

            "",

            332

        )

        Button(

            popup,

            "Notification Center",

            14,

            218,

            332,

            28,

            function()

                popup:Hide()
                Open()

            end

        )

    end

    popup.Title:SetText(

        record.test

        and "TEST NOTIFICATION"

        or "NEW PERSONAL ORDER"

    )

    popup.Body:SetText(
        Details(record)
    )

    local V = NC.VisualIdentity

    if V and type(V.PrepareWindow) == "function" then

        V.PrepareWindow(popup)

    end

    local M = NC.NotificationPolish112

    if M and type(M.PrepareWindow) == "function" then

        M.PrepareWindow(popup)

    end

    popup:Show()

end

-- ================================================================
-- CREATE TEST NOTIFICATION
-- ================================================================

local function TestRecord(target)

    return {

        id = NewID(),

        recipe = 1228950,

        name = "Adherent's Silken Shroud",

        profession = "Tailoring",

        customer = A.GetPlayerName()
            or "Test Customer",

        crafter = target,

        tip = 25000000,

        duration = 0,

        recraft = false,

        test = true,

        time = GetServerTime()

    }

end

local lastRouteTest164 = -60

SLASH_NEWCRAFTROUTETEST1641 =
    "/ncnotifyroute"

SlashCmdList.NEWCRAFTROUTETEST164 =
    function()

        local now = GetTime()

        if now - lastRouteTest164 < 60 then

            Print("Please wait before repeating the notification test.")

            return

        end

        local entry, isTest =
            NC.GetCatalogEntry(1228950)

        if not entry
            or isTest
            or not entry.crafter then

            Print("Notification test recipe unavailable.")

            return

        end

        lastRouteTest164 = now

        local record =
            TestRecord(entry.crafter)

        Print(

            "Testing notification routing for " ..

            entry.crafter ..

            " (no real order)."

        )

        RouteAndDeliver(record)

    end

local function Test()

    local d = DB()

    if not d.enabled then

        Print(
            "Enable notifications first."
        )

        return

    end

    SaveIncoming(

        TestRecord(

            A.GetPlayerName()
            or "Test Crafter"

        )

    )

end

-- ================================================================
-- NOTIFICATION SETTINGS
-- ================================================================

local options = {

    {
        "enabled",
        "New order notifications"
    },

    {
        "sound",
        "Play notification sound"
    },

    {
        "popup",
        "Show notification popup"
    },

    {
        "alts",
        "Notify on other characters"
    },

    {
        "save",
        "Save incoming notifications"
    }

}

-- ================================================================
-- REFRESH NOTIFICATION CENTER
-- ================================================================

Refresh = function()

    if not panel
        or not panel:IsShown() then

        return

    end

    local d = DB()

    for k, check in pairs(panel.Checks) do

        check:SetChecked(d[k])

    end

    index = math.max(

        1,

        math.min(
            index,
            #d.history
        )

    )

    local record =
        d.history[index]

    panel.Body:SetText(

        Details(record)

    )

    panel.Page:SetText(

        record

        and (

            index

            .. " / "

            .. #d.history

            .. "  -  "

            .. date(
                "%d.%m. %H:%M",
                record.time
            )

        )

        or "0 / 0"

    )

    panel.Prev:SetEnabled(
        index > 1
    )

    panel.Next:SetEnabled(
        index < #d.history
    )

end

-- ================================================================
-- NOTIFICATION CENTER WINDOW
-- ================================================================

Open = function()

    if not panel then

        panel = Window(

            "NewCraftNotificationsFrame",

            360,

            486,

            "NewCraft Notifications",

            0

        )

        panel.Checks = {}

        -- ========================================================
        -- CHECKBOX SETTINGS
        -- ========================================================

        for i, option in ipairs(options) do

            local k, label =
                option[1],
                option[2]

            local c = CreateFrame(

                "CheckButton",

                nil,

                panel,

                "UICheckButtonTemplate"

            )

            c:SetSize(22, 22)

            c:SetPoint(

                "TOPLEFT",

                panel,

                "TOPLEFT",

                14,

                -51 - (i - 1) * 25

            )

            c.Text = Text(

                c,

                "GameFontHighlightSmall",

                26,

                5,

                label,

                285

            )

            c:SetScript(

                "OnClick",

                function(self)

                    DB()[k] =
                        self:GetChecked() == true

                    Refresh()

                end

            )

            panel.Checks[k] = c

        end

        -- ========================================================
        -- TEST NOTIFICATION BUTTON
        -- ========================================================

        Button(

            panel,

            "Test Notification",

            14,

            183,

            332,

            28,

            Test

        )

        Line(panel, 222)

        -- ========================================================
        -- NOTIFICATION HISTORY
        -- ========================================================

        Text(

            panel,

            "GameFontNormalSmall",

            14,

            231,

            "NOTIFICATION HISTORY"

        )

        panel.Body = Text(

            panel,

            "GameFontHighlight",

            14,

            252,

            "",

            332

        )

        -- ========================================================
        -- HISTORY NAVIGATION
        -- ========================================================

        panel.Page = Text(

            panel,

            "GameFontHighlightSmall",

            58,

            425,

            "",

            244

        )

        panel.Page:SetJustifyH("CENTER")

        panel.Prev = Button(

            panel,

            "<",

            14,

            419,

            34,

            26,

            function()

                index = index - 1

                Refresh()

            end

        )

        panel.Next = Button(

            panel,

            ">",

            312,

            419,

            34,

            26,

            function()

                index = index + 1

                Refresh()

            end

        )

        -- ========================================================
        -- DELETE NOTIFICATION
        -- ========================================================

        Button(

            panel,

            "Delete selected notification",

            14,

            451,

            332,

            24,

            function()

                if DB().history[index] then

                    table.remove(
                        DB().history,
                        index
                    )

                    Refresh()

                end

            end

        )

        panel:SetScript(

            "OnShow",

            Refresh

        )

    end

    if NC.CrafterImprovements then

        NC.CrafterImprovements.AttachSettings(panel)

    end

    panel:Show()

    Refresh()

end

N.Open = Open

-- ================================================================
-- CONTROL CENTER INTEGRATION
-- ================================================================

local function InstallAdminButton()

    local f =
        _G.NewCraftControlCenterFrame

    if not f or adminButton then
        return
    end

    local oldHeight =
        f:GetHeight()

    f:SetHeight(
        oldHeight + 38
    )

    adminButton = Button(

        f,

        "Notification Settings",

        14,

        oldHeight - 1,

        f:GetWidth() - 28,

        28,

        Open

    )

end

-- ================================================================
-- SLASH COMMANDS
-- ================================================================

SLASH_NEWCRAFTNOTIFY1 = "/ncnotify"

SlashCmdList.NEWCRAFTNOTIFY = function(message)

    local command, args =
        (message or ""):match(
            "^%s*(%S*)%s*(.-)%s*$"
        )

    command = command:lower()

    -- LOCAL TEST

    if command == "test" then

        Test()

    -- REMOTE TEST

    elseif command == "sendtest" then

        local route = FullName(args)

        if not route

            or Key(route) ==
                Key(A.GetPlayerName()) then

            Print(

                "Usage: /ncnotify sendtest Name-Realm (another player)"

            )

            return

        end

        Deliver(

            TestRecord(route),

            route,

            false

        )

    -- OPEN NOTIFICATION CENTER

    else

        Open()

    end

end

-- ================================================================
-- EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:RegisterEvent("CHAT_MSG_ADDON")

events:RegisterEvent(
    "CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE"
)

events:SetScript(

    "OnEvent",

    function(_, event, ...)

        if event == "PLAYER_LOGIN" then

            DB()

            -- Register communication prefix.

            local result = Safe(

                C_ChatInfo.RegisterAddonMessagePrefix,

                PREFIX

            )

            registered =

                result == 0

                or result == true

                or Safe(

                    C_ChatInfo.IsAddonMessagePrefixRegistered,

                    PREFIX

                ) == true

            -- Silent Mode.

            local filter =

                ChatFrameUtil

                and ChatFrameUtil.AddMessageEventFilter

                or ChatFrame_AddMessageEventFilter

            if type(filter) == "function" then

                silent = pcall(

                    filter,

                    "CHAT_MSG_SYSTEM",

                    Filter

                )

            end

            -- Observe actual crafting order placement.

            if not installed
                and C_CraftingOrders
                and type(C_CraftingOrders.PlaceNewOrder)
                    == "function" then

                hooksecurefunc(

                    C_CraftingOrders,

                    "PlaceNewOrder",

                    function(info)

                        pcall(
                            Capture,
                            info
                        )

                    end

                )

                installed = true

            end

            -- Control Center button and cache cleanup.

            C_Timer.NewTicker(

                1,

                function()

                    InstallAdminButton()

                    local now = GetTime()

                    for k, v in pairs(peers) do

                        if now - v.time > 45 then
                            peers[k] = nil
                        end

                    end

                    for k, v in pairs(seen) do

                        if now - v > 600 then
                            seen[k] = nil
                        end

                    end

                    for k, v in pairs(lastSender) do

                        if now - v > 600 then
                            lastSender[k] = nil
                        end

                    end

                    for k, v in pairs(muted) do

                        if now > v then
                            muted[k] = nil
                        end

                    end

                end

            )

        elseif event == "CHAT_MSG_ADDON" then

            Receive(...)

        elseif event ==
            "CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE" then

            OnPlacement(...)

        end

    end

)
