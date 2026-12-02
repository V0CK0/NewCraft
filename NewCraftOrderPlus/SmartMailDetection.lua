local _, NC = ...

-- NC_SMART_MAIL_DETECTION_V3

local M = {
    status = "Waiting for login"
}

NC.SmartMailDetection = M

local D = NC.CompletionDelivery

if not D then return end

local GRACE = 15
local POLL_INTERVAL = 5
local EMPTY_CONFIRM = 2

local loginAt
local detectedAt
local emptySince
local lastVerified
local mailboxClosedAt

local due
local token = 0
local shown = 0
local rearmed = 0

local PREFIX = "|cFFF1C40F[NewCraft+]|r "

-- ================================================================
-- SAFE API VALUES
-- ================================================================

local function Secret(v)

    return type(issecretvalue) == "function"
        and issecretvalue(v)

end

local function IsConsortium(v)

    if Secret(v)
        or type(v) ~= "string" then

        return false

    end

    return v:match("^%s*(.-)%s*$"):lower()
        == "artisan's consortium"

end

-- ================================================================
-- NATIVE MAIL SIGNAL
-- ================================================================

local function Signal()

    local locale = GetLocale()

    if locale ~= "enUS"
        and locale ~= "enGB" then

        return false, "Unsupported mail locale", false

    end

    local ok, unread = pcall(HasNewMail)

    if not ok or Secret(unread) then

        return false, "Mail indicator unavailable", false

    end

    if unread == false then

        return false, "No unread mail", true

    end

    if unread ~= true then

        return false, "Mail indicator unavailable", false

    end

    local success, a, b, c =
        pcall(GetLatestThreeSenders)

    if not success then

        return false, "Mail senders unavailable", false

    end

    if IsConsortium(a)
        or IsConsortium(b)
        or IsConsortium(c) then

        return true, "Artisan's Consortium detected", false

    end

    return false, "No Consortium mail detected", false

end

-- ================================================================
-- PERSISTENT MAIL EPISODE
--
-- Reuse existing V2 storage.
-- Reset only after observing a stable empty mail signal.
-- ================================================================

local function Episode(guid)

    local db = NewCraftOrderPlusDB

    if type(db) ~= "table" then
        return
    end

    if type(db.smartMailPriorityV2) ~= "table" then

        db.smartMailPriorityV2 = {}

    end

    local episodes = db.smartMailPriorityV2

    if type(episodes[guid]) ~= "table" then

        episodes[guid] = {}

    end

    return episodes[guid]

end

-- ================================================================
-- ACTIVE ORDERS
-- ================================================================

local function Pending(guid)

    local list = {}
    local active = 0

    local H = NC.OrderHistory

    for _, r in ipairs(D.Rows()) do

        if type(r) == "table"
            and r.characterGUID == guid
            and D.Active(r) then

            active = active + 1

            local seen =
                H
                and H.MailPrioritySeenV2
                and H.MailPrioritySeenV2(r)

            if r.localID
                and not r.ncDeliveryID
                and not r.ncDeliveryPending
                and not r.ncMailHintV1
                and not r.ncMailPriorityV2
                and not seen then

                list[#list + 1] = r

            end

        end

    end

    return list, active

end

-- ================================================================
-- COALESCED TIMER
-- ================================================================

local Check

local function Schedule(delay)

    delay = math.max(
        0.1,
        delay or 1
    )

    local deadline =
        GetTime() + delay

    if due and due <= deadline then
        return
    end

    due = deadline

    token = token + 1

    local current = token

    C_Timer.After(delay, function()

        if current ~= token then
            return
        end

        due = nil

        local ok, err = pcall(Check)

        if not ok then

            M.status =
                "Error: " .. tostring(err)

        end

    end)

end

-- ================================================================
-- VERIFIED COMPLETION COORDINATION
-- ================================================================

function M.OnVerified(r)

    if type(r) ~= "table" then
        return false
    end

    local guid = D.GUID(UnitGUID("player"))

    if guid
        and r.characterGUID == guid then

        lastVerified = GetTime()

        Schedule(0.2)

    end

    -- Preserve single-order duplicate protection.
    -- Never change the actual order completion state here.

    return type(r.ncMailPriorityV2) == "number"

end

-- ================================================================
-- MAIL EPISODE RESET
-- ================================================================

local function Rearm(episode)

    if episode.notified then

        episode.notified = nil

        episode.rearmedAt =
            GetServerTime()

        rearmed = rearmed + 1

    end

    detectedAt = nil

    M.status =
        "Mailbox clear | Ready for next mail"

end

-- ================================================================
-- MAIN DETECTION
-- ================================================================

Check = function()

    if not loginAt then return end

    local guid = D.GUID(
        UnitGUID("player")
    )

    if not guid then return end

    local episode = Episode(guid)

    if not episode then return end

    local now = GetTime()

    -- Do not show mail notifications while the mailbox
    -- is already open.

    if MailFrame
        and MailFrame:IsShown() then

        emptySince = nil

        M.status = "Mailbox open"

        return

    end

    local present, reason, empty =
        Signal()

    -- ============================================================
    -- EMPTY MAIL SIGNAL
    --
    -- Unlike V2, this is checked regularly, even when
    -- there are no active crafting orders.
    -- ============================================================

    if not present then

        detectedAt = nil

        if empty then

            -- Avoid interpreting the initial empty API
            -- response during login as collected mail.

            local safeToReset =
                now - loginAt >= 20
                or mailboxClosedAt ~= nil

            if not safeToReset then

                emptySince = nil

                M.status =
                    "Waiting for initial mail data"

                return

            end

            emptySince =
                emptySince or now

            local remaining =
                EMPTY_CONFIRM - (now - emptySince)

            if remaining > 0 then

                M.status =
                    "Confirming empty mailbox signal"

                Schedule(remaining)

                return

            end

            Rearm(episode)

        else

            emptySince = nil

            M.status = reason

        end

        return

    end

    -- New positive mail signal.

    emptySince = nil

    detectedAt =
        detectedAt or now

    -- Existing unread mail episode.
    -- Do not repeat it after relogging.

    if episode.notified then

        M.status =
            "Current mail episode already notified"

        return

    end

    local pending, active =
        Pending(guid)

    -- ============================================================
    -- GREEN NOTIFICATION PRIORITY
    -- ============================================================

    if #pending == 0 then

        if lastVerified
            and lastVerified >= detectedAt - GRACE then

            episode.notified = true

            M.status =
                "Verified notification has priority"

        else

            M.status =
                "No pending hints"

        end

        return

    end

    local remaining =
        GRACE - (now - detectedAt)

    if remaining > 0 then

        M.status =
            "Verified completion priority | "
            .. math.ceil(remaining)
            .. "s"

        Schedule(remaining)

        return

    end

    -- Do not suppress a different pending order
    -- merely because another order was just verified.

    if InCombatLockdown
        and InCombatLockdown() then

        M.status =
            "Waiting for combat to end"

        return

    end

    local H = NC.OrderHistory

    if not H
        or type(H.ShowCraftingMailHint) ~= "function" then

        M.status =
            "Mail renderer unavailable"

        return

    end

    local ok, why =
        H.ShowCraftingMailHint()

    if not ok then

        M.status =
            why or "Notification deferred"

        if why == "Notification busy" then

            Schedule(5)

        end

        return

    end

    -- ============================================================
    -- NOTIFICATION DISPLAYED
    -- ============================================================

    episode.notified = true

    episode.notifiedAt =
        GetServerTime()

    shown = shown + 1

    if active == 1
        and #pending == 1 then

        pending[1].ncMailPriorityV2 =
            GetServerTime()

        M.status =
            "Mail hint displayed | Single order"

    else

        M.status =
            "Mail hint displayed | Multiple orders"

    end

end

-- ================================================================
-- BLIZZARD EVENTS
-- ================================================================

local frame = CreateFrame("Frame")

for _, event in ipairs({

    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "UPDATE_PENDING_MAIL",
    "MAIL_SHOW",
    "MAIL_CLOSED",
    "PLAYER_REGEN_ENABLED"

}) do

    frame:RegisterEvent(event)

end

local ticker

frame:SetScript("OnEvent", function(_, event)

    if event == "PLAYER_LOGIN" then

        loginAt = GetTime()

        emptySince = nil
        detectedAt = nil

        Schedule(1)

        if not ticker then

            ticker = C_Timer.NewTicker(

                POLL_INTERVAL,

                function()

                    Schedule(0.1)

                end

            )

        end

        for _, seconds in ipairs({
            5, 20, 60
        }) do

            C_Timer.After(seconds, function()

                Schedule(0.1)

            end)

        end

    elseif event == "MAIL_SHOW" then

        emptySince = nil

        M.status = "Mailbox open"

    elseif event == "MAIL_CLOSED" then

        mailboxClosedAt = GetTime()

        emptySince = nil

        -- Several checks are used because the mail signal
        -- may update asynchronously after collecting items.

        Schedule(0.5)

        C_Timer.After(3, function()

            Schedule(0.1)

        end)

        C_Timer.After(8, function()

            Schedule(0.1)

        end)

        C_Timer.After(15, function()

            Schedule(0.1)

        end)

    elseif event == "UPDATE_PENDING_MAIL" then

        Schedule(0.1)

    else

        Schedule(1)

    end

end)

-- ================================================================
-- READ-ONLY DIAGNOSTICS
-- ================================================================

SLASH_NEWCRAFTMAILSTATUS1 =
    "/ncmailstatus"

SlashCmdList.NEWCRAFTMAILSTATUS = function()

    local present, reason =
        Signal()

    local guid = D.GUID(
        UnitGUID("player")
    )

    local pending = {}
    local active = 0
    local locked = false

    if guid then

        pending, active =
            Pending(guid)

        local episode =
            Episode(guid)

        locked =
            episode
            and episode.notified == true
            or false

    end

    print(
        PREFIX
        .. "Smart Mail V3: "
        .. M.status
    )

    print(
        PREFIX
        .. "Consortium: "
        .. tostring(present)
        .. " | "
        .. reason
    )

    print(
        PREFIX
        .. "Active: "
        .. active
        .. " | Pending hints: "
        .. #pending
        .. " | Displayed: "
        .. shown
    )

    print(
        PREFIX
        .. "Mail episode: "
        .. (locked and "LOCKED" or "READY")
        .. " | Rearmed: "
        .. rearmed
    )

end