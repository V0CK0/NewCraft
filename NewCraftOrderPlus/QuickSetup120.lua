local ADDON_NAME, NC = ...

-- ================================================================
-- COMMUNITY INTEGRATION 165
-- ================================================================

do

    local C = {}

    NC.Community = C

    C.ClubID = 209735712
    C.InviteCode = "gWLdwBafPYz"
    C.Name = "NewCraft"

    local GOLD = "|cFFFFD700"
    local GREEN = "|cFF55EE88"
    local ORANGE = "|cFFFFAA33"
    local GRAY = "|cFFAAAAAA"
    local R = "|r"

    local membership = "UNKNOWN"
    local initialized = false

    local listeners =
        setmetatable({}, { __mode = "k" })

    local hints =
        setmetatable({}, { __mode = "k" })

    local function Print(message)

        print(
            GOLD .. "[NewCraft+] " .. R ..
            tostring(message)
        )

    end

    -- ============================================================
    -- EXACT COMMUNITY MEMBERSHIP
    -- ============================================================

    function C.GetState()

        return membership

    end

    function C.IsConnected()

        return membership == "CONNECTED"

    end

    function C.GetStatusText()

        if membership == "CONNECTED" then

            return GREEN .. "CONNECTED" .. R

        elseif membership == "NOT_CONNECTED" then

            return ORANGE .. "NOT CONNECTED" .. R

        end

        return GRAY .. "CHECKING..." .. R

    end

    function C.Refresh()

        membership = "UNKNOWN"

        if C_Club
            and type(C_Club.GetSubscribedClubs) == "function" then

            local ok, clubs = pcall(
                C_Club.GetSubscribedClubs
            )

            if ok and type(clubs) == "table" then

                if initialized or #clubs > 0 then

                    membership = "NOT_CONNECTED"

                end

                for _, club in ipairs(clubs) do

                    if club.clubId == C.ClubID then

                        membership = "CONNECTED"

                        break

                    end

                end

            end

        end

        for widget, callback in pairs(listeners) do

            if widget:IsVisible() then

                pcall(
                    callback,
                    widget,
                    membership
                )

            end

        end

        return membership

    end

    -- ============================================================
    -- EVENT-DRIVEN UI UPDATES
    -- No repeating timers.
    -- ============================================================

    function C.Bind(widget, callback)

        listeners[widget] = callback

        widget:HookScript(

            "OnShow",

            function(self)

                C.Refresh()

                callback(
                    self,
                    membership
                )

            end

        )

        callback(
            widget,
            membership
        )

    end

    -- ============================================================
    -- OPEN OR JOIN COMMUNITY
    -- Membership always requires player confirmation.
    -- ============================================================

    local function InviteLink()

        return GOLD ..

            "|HclubTicket:" ..

            C.InviteCode ..

            "|h[Join NewCraft Community]|h" ..

            R

    end

    -- COMMUNITY JOIN FIX 167

    local function LoadCommunityUI()

        if not CommunitiesFrame then

            if C_AddOns
                and type(C_AddOns.LoadAddOn) == "function" then

                pcall(
                    C_AddOns.LoadAddOn,
                    "Blizzard_Communities"
                )

            elseif type(LoadAddOn) == "function" then

                pcall(
                    LoadAddOn,
                    "Blizzard_Communities"
                )

            end

        end

        return CommunitiesFrame

    end

    local function OpenCommunityUI()

        local frame = LoadCommunityUI()

        if not frame
            or not frame:IsShown() then

            if type(ToggleCommunitiesFrame) == "function" then

                pcall(
                    ToggleCommunitiesFrame
                )

            elseif frame and type(ShowUIPanel) == "function" then

                pcall(
                    ShowUIPanel,
                    frame
                )

            end

        end

        return CommunitiesFrame
            and CommunitiesFrame:IsShown()

    end

    local lastInviteRequest = -10

    -- COMMUNITY JOIN FIX 168

    local ticketPending168 = false
    local ticketSerial168 = 0

    local ticketEvents168 =
        CreateFrame("Frame")

    local function OpenNative168()

        if not CommunitiesFrame then

            if C_AddOns
                and C_AddOns.LoadAddOn then

                pcall(
                    C_AddOns.LoadAddOn,
                    "Blizzard_Communities"
                )

            end

        end

        if not CommunitiesFrame
            or not CommunitiesFrame:IsShown() then

            if type(ToggleCommunitiesFrame) == "function" then

                pcall(ToggleCommunitiesFrame)

            end

        end

        if CommunitiesFrame
            and not CommunitiesFrame:IsShown()
            and type(ShowUIPanel) == "function" then

            pcall(
                ShowUIPanel,
                CommunitiesFrame
            )

        end

        if CommunitiesFrame
            and CommunitiesFrame:IsVisible() then

            return CommunitiesFrame

        end

        return nil

    end

    local function StopRequest168()

        ticketPending168 = false

        ticketEvents168:UnregisterEvent(
            "CLUB_TICKET_RECEIVED"
        )

    end

    -- ========================================================
    -- NATIVE MANUAL JOIN FALLBACK
    -- ========================================================

    local function ManualJoin168(reason)

        StopRequest168()

        if reason then

            Print(
                ORANGE ..
                tostring(reason) ..
                R
            )

        end

        if InCombatLockdown() then
            return
        end

        local ui = OpenNative168()

        if ui
            and type(AddCommunitiesFlow_Toggle) == "function" then

            local shown = false

            if type(AddCommunitiesFlow_IsShown) == "function" then

                local ok, value =
                    pcall(AddCommunitiesFlow_IsShown)

                shown = ok and value

            end

            if not shown then

                pcall(
                    AddCommunitiesFlow_Toggle
                )

            end

        end

        Print(

            "Join Community - invite code: " ..

            GOLD ..

            C.InviteCode ..

            R

        )

    end

    -- ========================================================
    -- DISPLAY REAL SERVER INVITATION
    -- ========================================================

    local function ShowTicket168(ticketID, clubInfo)

        if InCombatLockdown() then
            return false
        end

        if type(clubInfo) ~= "table"
            or clubInfo.clubId ~= C.ClubID then

            return false

        end

        local ui = OpenNative168()

        if not ui
            or not ui.CommunitiesList then

            return false

        end

        local list =
            ui.CommunitiesList

        if type(list.AddTicket) ~= "function" then
            return false
        end

        local ok, err = pcall(

            function()

                list:AddTicket(

                    ticketID,

                    clubInfo

                )

                if type(ui.SelectClub) == "function" then

                    ui:SelectClub(
                        C.ClubID,
                        true
                    )

                end

            end

        )

        if not ok then

            Print(
                "Community invitation error: " ..
                tostring(err)
            )

            return false

        end

        if ui.TicketFrame
            and ui.TicketFrame:IsVisible() then

            return true

        end

        return false

    end

    -- ========================================================
    -- SERVER RESPONSE EVENT
    -- ========================================================

    ticketEvents168:SetScript(

        "OnEvent",

        function(self, event, ticketID)

            if event ~= "CLUB_TICKET_RECEIVED"
                or not ticketPending168
                or ticketID ~= C.InviteCode then

                return

            end

            StopRequest168()

            local ok, errorCode, clubInfo = pcall(

                C_Club.GetLastTicketResponse,

                ticketID

            )

            if not ok then

                ManualJoin168(
                    "Could not read invitation response."
                )

                return

            end

            if not Enum
                or not Enum.ClubErrorType
                or errorCode ~=
                    Enum.ClubErrorType.ErrorCommunitiesNone then

                ManualJoin168(

                    "Invitation response: " ..

                    tostring(errorCode)

                )

                return

            end

            if type(clubInfo) ~= "table"
                or clubInfo.clubId ~= C.ClubID then

                ManualJoin168(
                    "Community invitation could not be verified."
                )

                return

            end

            C.Refresh()

            if C.IsConnected() then

                C.Open()

                return

            end

            if not ShowTicket168(ticketID, clubInfo) then

                ManualJoin168(
                    "Open the native join dialog."
                )

            end

        end

    )

    -- ========================================================
    -- SHARED JOIN / OPEN BUTTON
    -- ========================================================

    function C.Open()

        if InCombatLockdown() then

            Print(
                "Open the community outside combat."
            )

            return

        end

        C.Refresh()

        local ui =
            OpenNative168()

        -- Already a member.

        if C.IsConnected() then

            if ui
                and type(ui.SelectClub) == "function" then

                local ok = pcall(

                    ui.SelectClub,

                    ui,

                    C.ClubID,

                    true

                )

                if ok then
                    return
                end

            end

            Print(
                "Press J and select NewCraft."
            )

            return

        end

        -- Avoid duplicate requests.

        if ticketPending168 then
            return
        end

        if not ui then

            ManualJoin168(
                "Community window could not be opened."
            )

            return

        end

        -- Reuse an invitation already loaded by Blizzard.

        local list =
            ui.CommunitiesList

        if list
            and type(list.GetTicketInfoForClubId) == "function" then

            local ok, ticket = pcall(

                list.GetTicketInfoForClubId,

                list,

                C.ClubID

            )

            if ok
                and type(ticket) == "table"
                and ticket.ticketId == C.InviteCode then

                if ShowTicket168(
                    ticket.ticketId,
                    ticket.clubInfo
                ) then

                    return

                end

            end

        end

        -- Validate available API.

        if not C_Club
            or type(C_Club.RequestTicket) ~= "function"
            or type(C_Club.GetLastTicketResponse) ~= "function" then

            ManualJoin168(
                "Automatic invitation lookup unavailable."
            )

            return

        end

        -- Register before sending the request.

        local registered = pcall(

            ticketEvents168.RegisterEvent,

            ticketEvents168,

            "CLUB_TICKET_RECEIVED"

        )

        if not registered then

            ManualJoin168(
                "Invitation event unavailable."
            )

            return

        end

        ticketPending168 = true

        ticketSerial168 =
            ticketSerial168 + 1

        local serial =
            ticketSerial168

        local ok, err = pcall(

            C_Club.RequestTicket,

            C.InviteCode

        )

        if not ok then

            ManualJoin168(

                "Invitation request failed: " ..

                tostring(err)

            )

            return

        end

        -- One-time timeout, no repeating ticker.

        C_Timer.After(

            8,

            function()

                if ticketPending168
                    and ticketSerial168 == serial then

                    ManualJoin168(

                        "No response to community invitation."

                    )

                end

            end

        )

    end

    -- ============================================================
    -- SELECTABLE INVITE CODE
    -- ============================================================

    -- ========================================================
    -- COMMUNITY LAYOUT FIX 169
    -- Move Quick Setup aside while Blizzard Communities is open.
    -- ========================================================

    local dockedSetup169

    local hookedFrames169 =
        setmetatable({}, { __mode = "k" })

    local function RestoreSetup169()

        local saved = dockedSetup169

        if not saved then
            return
        end

        dockedSetup169 = nil

        local setup = saved.frame

        setup:ClearAllPoints()

        for _, point in ipairs(saved.points) do

            setup:SetPoint(
                point[1],
                point[2],
                point[3],
                point[4],
                point[5]
            )

        end

        setup:SetFrameStrata(
            saved.strata
        )

    end

    local function DockSetup169(setup)

        if not setup
            or not setup:IsVisible() then

            return

        end

        if dockedSetup169 then

            if dockedSetup169.frame == setup then
                return
            end

            RestoreSetup169()

        end

        local points = {}

        for i = 1, setup:GetNumPoints() do

            points[i] = {
                setup:GetPoint(i)
            }

        end

        if #points == 0 then
            return
        end

        dockedSetup169 = {

            frame = setup,

            points = points,

            strata = setup:GetFrameStrata()

        }

        -- Move only the NewCraft window.
        -- Never modify Blizzard window anchors.

        setup:ClearAllPoints()

        setup:SetPoint(

            "RIGHT",

            UIParent,

            "RIGHT",

            -24,

            0

        )

        -- On narrow displays, give Blizzard UI priority.

        local scaleRatio =

            setup:GetEffectiveScale() /

            UIParent:GetEffectiveScale()

        local setupWidth =

            setup:GetWidth() * scaleRatio

        local available =

            UIParent:GetWidth() / 2

            - setupWidth

            - 24

        if available < 270 then

            setup:SetFrameStrata("LOW")

        end

    end

    function C.OpenFromSetup(setup)

        if InCombatLockdown() then

            C.Open()

            return

        end

        DockSetup169(setup)

        local ok, err = pcall(C.Open)

        if not ok then

            RestoreSetup169()

            Print(
                "Community error: " ..
                tostring(err)
            )

            return

        end

        local native = CommunitiesFrame

        if not native or not native:IsShown() then

            RestoreSetup169()

            return

        end

        if not hookedFrames169[native] then

            native:HookScript(

                "OnHide",

                function()

                    RestoreSetup169()

                end

            )

            hookedFrames169[native] = true

        end

    end

    function C.CreateCodeBox(parent, width)

        local edit = CreateFrame(

            "EditBox",

            nil,

            parent,

            "InputBoxTemplate"

        )

        edit:SetSize(width, 26)

        edit:SetAutoFocus(false)

        edit:SetFontObject(
            GameFontHighlight
        )

        edit:SetJustifyH("CENTER")

        edit:SetText(C.InviteCode)

        edit:SetScript(

            "OnEditFocusGained",

            function(self)

                self:HighlightText()

            end

        )

        edit:SetScript(

            "OnEscapePressed",

            function(self)

                self:ClearFocus()

            end

        )

        edit:SetScript(

            "OnEnterPressed",

            function(self)

                self:ClearFocus()

            end

        )

        edit:SetScript(

            "OnTextChanged",

            function(self, userInput)

                if userInput then

                    self:SetText(
                        C.InviteCode
                    )

                    self:HighlightText()

                end

            end

        )

        return edit

    end

    -- ============================================================
    -- CRAFTING PANEL COMMUNITY HINT
    --
    -- Does not change the real crafter status.
    -- Does not block order placement.
    -- ============================================================

    function C.Hint(label, status)

        if not label or InCombatLockdown() then
            return
        end

        local hint = hints[label]

        local show =

            status == "UNKNOWN"

            and membership == "NOT_CONNECTED"

        if not show then

            if hint then
                hint:Hide()
            end

            return

        end

        if not hint then

            hint = CreateFrame(

                "Button",

                nil,

                label:GetParent()

            )

            hint:SetAllPoints(label)

            hint:EnableMouse(true)

            hint:SetScript(

                "OnClick",

                function()

                    C.Open()

                end

            )

            hint:SetScript(

                "OnEnter",

                function(self)

                    GameTooltip:SetOwner(
                        self,
                        "ANCHOR_RIGHT"
                    )

                    GameTooltip:SetText(
                        "NewCraft Community",
                        1, 0.84, 0
                    )

                    GameTooltip:AddLine(

                        "Crafter availability could not be verified.",

                        1, 1, 1,

                        true

                    )

                    GameTooltip:AddLine(

                        "Join our community for cross-faction communication and order notifications.",

                        0.8, 0.8, 0.8,

                        true

                    )

                    GameTooltip:AddLine(

                        "Click to open the invitation.",

                        1, 0.84, 0

                    )

                    GameTooltip:Show()

                end

            )

            hint:SetScript(

                "OnLeave",

                function()

                    GameTooltip:Hide()

                end

            )

            hint:SetScript(

                "OnHide",

                function(self)

                    if GameTooltip:IsOwned(self) then

                        GameTooltip:Hide()

                    end

                end

            )

            hints[label] = hint

        end

        label:SetText(
            ORANGE .. "UNKNOWN*" .. R
        )

        hint:Show()

    end

    -- ============================================================
    -- COMMUNITY EVENTS
    -- ============================================================

    local events =
        CreateFrame("Frame")

    for _, event in ipairs({

        "PLAYER_LOGIN",

        "PLAYER_ENTERING_WORLD",

        "INITIAL_CLUBS_LOADED",

        "CLUB_ADDED",

        "CLUB_REMOVED",

        "CLUB_REMOVED_MESSAGE"

    }) do

        pcall(
            events.RegisterEvent,
            events,
            event
        )

    end

    events:SetScript(

        "OnEvent",

        function(self, event)

            if event == "INITIAL_CLUBS_LOADED"
                or event == "CLUB_ADDED"
                or event == "CLUB_REMOVED"
                or event == "CLUB_REMOVED_MESSAGE" then

                initialized = true

            end

            C.Refresh()

        end

    )

    -- ============================================================
    -- COMMANDS
    -- ============================================================

    SLASH_NEWCRAFTCOMMUNITY1 =
        "/nccommunity"

    SlashCmdList.NEWCRAFTCOMMUNITY =
        function(message)

            if message == "status" then

                C.Refresh()

                Print(
                    "Community: " ..
                    C.GetStatusText()
                )

                Print(
                    "Club ID: " .. C.ClubID
                )

                return

            end

            if NC.CustomerDashboard
                and NC.CustomerDashboard.OpenCommunity then

                NC.CustomerDashboard.OpenCommunity()

            else

                C.Open()

            end

        end

end

local Q = {}

NC.QuickSetup120 = Q

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55EE88"
local GRAY = "|cFFAAAAAA"
local R = "|r"

local MEDIA =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\"

local frame
local page = 1
local draft
local original
local autoPending = false

-- ============================================================
-- SAVED VARIABLES
-- ============================================================

local function DB()

    NewCraftOrderPlusDB =
        NewCraftOrderPlusDB or {}

    return NewCraftOrderPlusDB

end

local function SetupDB()

    local db = DB()

    db.quickSetup120 =
        db.quickSetup120 or {}

    return db.quickSetup120

end

local function ClampScale(value)

    return math.max(
        75,
        math.min(
            125,
            tonumber(value) or 100
        )
    )

end

local function ReadSettings()

    local db = DB()

    local h = db.history91 or {}
    local c = db.controlCenter or {}
    local v = db.visual95 or {}

    return {

        minimap = c.showMinimap ~= false,

        alerts = h.alerts ~= false,

        sound = h.sound ~= false,

        scale = ClampScale(v.scale)

    }

end

local function CopySettings(source)

    return {

        minimap = source.minimap,
        alerts = source.alerts,
        sound = source.sound,
        scale = source.scale

    }

end

-- ============================================================
-- EXISTING SETTINGS INTEGRATION
-- ============================================================

local function ApplySettings()

    local db = DB()

    db.history91 =
        db.history91 or {}

    db.controlCenter =
        db.controlCenter or {}

    db.visual95 =
        db.visual95 or {}

    if draft.alerts ~= original.alerts then

        db.history91.alerts =
            draft.alerts

    end

    if draft.sound ~= original.sound then

        db.history91.sound =
            draft.sound

    end

    if draft.minimap ~= original.minimap then

        db.controlCenter.showMinimap =
            draft.minimap

    end

    local V = NC.VisualIdentity

    if draft.scale ~= original.scale then

        if V and type(V.SetScale) == "function" then

            V.SetScale(draft.scale)

        else

            db.visual95.scale =
                draft.scale

        end

    end

    if V and type(V.Refresh) == "function" then

        V.Refresh()

    end

end

local function OpenDashboard()

    local D = NC.CustomerDashboard

    if D and type(D.Open) == "function" then

        D.Open()

    end

end

-- ============================================================
-- UI HELPERS
-- ============================================================

local function Backdrop(f)

    f:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    f:SetBackdropColor(
        0.018, 0.018, 0.025, 0.98
    )

    f:SetBackdropBorderColor(
        241 / 255,
        196 / 255,
        15 / 255,
        1
    )

end

local function Label(
    parent, font, x, y, width, text
)

    local t = parent:CreateFontString(
        nil,
        "OVERLAY",
        font
    )

    t:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        x,
        -y
    )

    t:SetWidth(width)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(true)
    t:SetText(text or "")

    return t

end

local function CenterLabel(
    parent, font, y, text
)

    local t = Label(
        parent,
        font,
        14,
        y,
        parent:GetWidth() - 28,
        text
    )

    t:SetJustifyH("CENTER")

    return t

end

local function Line(parent, y)

    local line = parent:CreateTexture(
        nil,
        "ARTWORK"
    )

    line:SetPoint(
        "TOPLEFT",
        14,
        -y
    )

    line:SetPoint(
        "TOPRIGHT",
        -14,
        -y
    )

    line:SetHeight(1)

    line:SetColorTexture(
        0.40, 0.33, 0.10, 1
    )

    return line

end

local function Button(
    parent, text, x, y, width, height, callback
)

    local b = CreateFrame(
        "Button",
        nil,
        parent,
        "BackdropTemplate"
    )

    b:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        x,
        -y
    )

    b:SetSize(width, height)

    Backdrop(b)

    b:SetBackdropColor(
        0.15, 0.12, 0, 1
    )

    b.Text = b:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )

    b.Text:SetPoint("CENTER")

    b.Text:SetText(
        GOLD .. text .. R
    )

    b:SetScript(
        "OnClick",
        callback
    )

    return b

end

local function ToggleStyle(
    button, label, enabled
)

    button.Text:SetText(

        (enabled and GREEN or GRAY) ..

        label ..

        ": " ..

        (enabled and "ON" or "OFF") ..

        R

    )

    if enabled then

        button:SetBackdropColor(
            0.06, 0.18, 0.12, 1
        )

        button:SetBackdropBorderColor(
            0.33, 0.87, 0.53, 1
        )

    else

        button:SetBackdropColor(
            0.15, 0.12, 0, 1
        )

        button:SetBackdropBorderColor(
            0.50, 0.42, 0.15, 1
        )

    end

end

-- ============================================================
-- SETUP COMPLETION
-- ============================================================

local function Finish(save)

    if save then

        ApplySettings()

    end

    SetupDB().completed = true

    autoPending = false

    frame:Hide()

    OpenDashboard()

end

-- ============================================================
-- PAGE REFRESH
-- ============================================================

local function Refresh()

    if not frame then
        return
    end

    for i = 1, 4 do

        frame.Pages[i]:SetShown(
            i == page
        )

        frame.Progress[i]:SetColorTexture(

            page >= i and 241 / 255 or 0.16,

            page >= i and 196 / 255 or 0.16,

            page >= i and 15 / 255 or 0.16,

            1

        )

    end

    frame.Step:SetText(
        GRAY .. page .. " / 4" .. R
    )

    frame.Back:SetShown(
        page > 1
    )

    frame.Next:ClearAllPoints()

    if page == 1 then

        frame.Next:SetPoint(
            "TOPLEFT",
            frame,
            "TOPLEFT",
            14,
            -288
        )

        frame.Next:SetWidth(352)

        frame.Next.Text:SetText(
            GOLD .. "Get Started" .. R
        )

    else

        frame.Next:SetPoint(
            "TOPLEFT",
            frame,
            "TOPLEFT",
            132,
            -288
        )

        frame.Next:SetWidth(234)

        frame.Next.Text:SetText(

            GOLD ..

            (
                page < 4 and "Continue"
                or "Finish Setup"
            ) ..

            R

        )

    end

    ToggleStyle(
        frame.Minimap,
        "Show Minimap Button",
        draft.minimap
    )

    ToggleStyle(
        frame.Alerts,
        "Order Completed Alerts",
        draft.alerts
    )

    ToggleStyle(
        frame.Sound,
        "Notification Sound",
        draft.sound
    )

    frame.ScaleValue:SetText(
        GOLD .. draft.scale .. "%" .. R
    )

end

-- ============================================================
-- CREATE QUICK SETUP WINDOW
-- ============================================================

local function Create()

    if frame then
        return frame
    end

    frame = CreateFrame(

        "Frame",

        "NewCraftQuickSetup120",

        UIParent,

        "BackdropTemplate"

    )

    frame:SetSize(380, 370)

    frame:SetPoint(
        "CENTER",
        UIParent,
        "CENTER",
        0,
        0
    )

    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)

    Backdrop(frame)

    -- QUICK SETUP DESIGN 121

    Label(
        frame,
        "GameFontHighlightSmall",
        14, 13, 250,
        GRAY .. "QUICK SETUP" .. R
    )

    frame.Step = Label(
        frame,
        "GameFontHighlightSmall",
        310, 13, 54,
        ""
    )

    frame.Step:SetJustifyH("RIGHT")

    -- MOVABLE HEADER

    local header = CreateFrame(
        "Frame",
        nil,
        frame
    )

    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(28)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")

    header:SetScript(
        "OnDragStart",
        function()
            frame:StartMoving()
        end
    )

    header:SetScript(
        "OnDragStop",
        function()
            frame:StopMovingOrSizing()
        end
    )

    frame:HookScript(
        "OnHide",
        function()
            frame:StopMovingOrSizing()
        end
    )

    Line(frame, 28)

    frame.Progress = {}

    for i = 1, 4 do

        local segment =
            frame:CreateTexture(
                nil,
                "ARTWORK"
            )

        segment:SetSize(84, 3)

        segment:SetPoint(
            "TOPLEFT",
            frame,
            "TOPLEFT",
            14 + (i - 1) * 89,
            -40
        )

        frame.Progress[i] = segment

    end

    -- PAGE CONTAINERS

    frame.Pages = {}

    for i = 1, 4 do

        local p = CreateFrame(
            "Frame",
            nil,
            frame
        )

        p:SetSize(380, 226)

        p:SetPoint(
            "TOPLEFT",
            frame,
            "TOPLEFT",
            0,
            -52
        )

        frame.Pages[i] = p

    end

    -- ========================================================
    -- PAGE 1: WELCOME
    -- ========================================================

    local p = frame.Pages[1]

    local icon = p:CreateTexture(
        nil,
        "ARTWORK"
    )

    icon:SetSize(84, 84)

    icon:SetPoint(
        "TOP",
        0,
        -8
    )

    icon:SetTexture(
        MEDIA .. "NCLogo"
    )

    CenterLabel(
        p,
        "GameFontNormalLarge",
        103, GOLD .. "WELCOME TO NEWCRAFT+" ..
        R
    )

    CenterLabel(
        p,
        "GameFontHighlight",
        137, GRAY .. "A smarter way to order your crafted gear." ..
        R
    )

    CenterLabel(
        p,
        "GameFontHighlight",
        177, "Let's personalize your crafting experience."
    )

    -- ========================================================
    -- PAGE 2: PERSONALIZATION
    -- ========================================================

    p = frame.Pages[2]

    Label(
        p,
        "GameFontNormal",
        14, 4, 352,

        GOLD ..
        "PERSONALIZE YOUR EXPERIENCE" ..
        R
    )

    frame.Minimap = Button(

        p,

        "",

        14, 31, 352, 30,

        function()

            draft.minimap =
                not draft.minimap

            Refresh()

        end

    )

    frame.Alerts = Button(

        p,

        "",

        14, 68, 352, 30,

        function()

            draft.alerts =
                not draft.alerts

            Refresh()

        end

    )

    frame.Sound = Button(

        p,

        "",

        14, 105, 352, 30,

        function()

            draft.sound =
                not draft.sound

            Refresh()

        end

    )

    Line(p, 150)

    Label(
        p,
        "GameFontNormalSmall",
        14, 163, 352,

        GOLD ..
        "WINDOW SCALE" ..
        R
    )

    Button(

        p,

        "-",

        14, 188, 48, 28,

        function()

            draft.scale =
                ClampScale(
                    draft.scale - 5
                )

            Refresh()

        end

    )

    frame.ScaleValue = Label(
        p,
        "GameFontNormalLarge",
        70, 193, 240,
        ""
    )

    frame.ScaleValue:SetJustifyH(
        "CENTER"
    )

    Button(

        p,

        "+",

        318, 188, 48, 28,

        function()

            draft.scale =
                ClampScale(
                    draft.scale + 5
                )

            Refresh()

        end

    )

    -- ========================================================
    -- PAGE 3: READY
    -- ========================================================

    p = frame.Pages[3]

    local C = NC.Community

    CenterLabel(

        p,

        "GameFontNormalLarge",

        8,

        GOLD .. "JOIN OUR COMMUNITY" .. R

    )

    local status = CenterLabel(

        p,

        "GameFontNormal",

        35,

        C.GetStatusText()

    )

    CenterLabel(

        p,

        "GameFontHighlightSmall",

        60,

        "Connect with Horde and Alliance customers."

    )

    Label(

        p,

        "GameFontHighlight",

        24, 86, 332,

        GREEN .. "+ " .. R ..
        "Cross-faction communication"

    )

    Label(

        p,

        "GameFontHighlight",

        24, 107, 332,

        GREEN .. "+ " .. R ..
        "Live crafter availability"

    )

    Label(

        p,

        "GameFontHighlight",

        24, 128, 332,

        GREEN .. "+ " .. R ..
        "Order notifications"

    )

    local join = Button(

        p,

        "Join Community",

        14, 153, 352, 32,

        function()

            C.OpenFromSetup(frame)

        end

    )

    local invite = C.CreateCodeBox(
        p,
        174
    )

    invite:SetPoint(
        "TOP",
        p,
        "TOP",
        0,
        -191
    )

    C.Bind(

        p,

        function()

            status:SetText(
                C.GetStatusText()
            )

            join.Text:SetText(

                GOLD ..

                (
                    C.IsConnected()
                    and "Open Community"
                    or "Join Community"
                ) ..

                R

            )

        end

    )

    p:HookScript(

        "OnHide",

        function()

            invite:ClearFocus()

        end

    )

    -- Final setup page.

    p = frame.Pages[4]

    CenterLabel(
        p,
        "GameFontNormalLarge",
        12,

        GREEN ..
        "READY TO CRAFT!" ..
        R
    )

    CenterLabel(
        p,
        "GameFontHighlightSmall",
        42,

        GRAY ..
        "Your NewCraft+ experience is ready." ..
        R
    )

    Line(p, 70)

    Label(
        p,
        "GameFontNormal",
        14, 84, 352,

        GOLD ..
        "HOW TO PLACE AN ORDER" ..
        R
    )

    Label(
        p,
        "GameFontHighlight",
        14, 116, 352,

        "1. Open Crafting Orders."
    )

    Label(
        p,
        "GameFontHighlight",
        14, 143, 352,

        "2. Select your desired item."
    )

    Label(
        p,
        "GameFontHighlight",
        14, 170, 352,

        "3. Prepare and review your order."
    )

    Label(
        p,
        "GameFontHighlightSmall",
        14, 199, 352,

        GRAY ..
        "You always submit the order yourself." ..
        R
    )

    -- ========================================================
    -- NAVIGATION
    -- ========================================================

    frame.Back = Button(

        frame,

        "Back",

        14, 288, 110, 30,

        function()

            page = math.max(
                1,
                page - 1
            )

            Refresh()

        end

    )

    frame.Next = Button(

        frame,

        "Get Started",

        132, 288, 234, 30,

        function()

            if page < 4 then

                page = page + 1

                Refresh()

            else

                Finish(true)

            end

        end

    )

    local skip = CreateFrame(
        "Button",
        nil,
        frame
    )

    skip:SetSize(150, 22)

    skip:SetPoint(
        "TOP",
        frame,
        "TOP",
        0,
        -322
    )

    local skipText =
        skip:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlightSmall"
        )

    skipText:SetPoint("CENTER")

    skipText:SetText(
        GRAY .. "Skip Setup" .. R
    )

    skip:SetScript(

        "OnClick",

        function()

            Finish(false)

        end

    )

    Line(frame, 347)

    CenterLabel(
        frame,
        "GameFontHighlightSmall",
        353, GRAY .. "Craft smarter. Pay less." ..
        R
    )

    frame:Hide()

    return frame

end

-- ============================================================
-- OPEN SETUP
-- ============================================================

function Q.Open()

    if InCombatLockdown() then

        autoPending = true

        return

    end

    if frame and frame:IsShown() then
        return
    end

    Create()

    original = ReadSettings()

    draft = CopySettings(
        original
    )

    page = 1

    frame:SetScale(

        math.min(

            original.scale / 100,

            (UIParent:GetWidth() - 24) / 380,

            (UIParent:GetHeight() - 24) / 370

        )

    )

    Refresh()

    frame:Show()

end

-- ============================================================
-- SETTINGS BUTTON
-- ============================================================

local function StripColors(text)

    if type(text) ~= "string" then
        return ""
    end

    return text
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")

end

local function FindBack(parent, depth)

    if depth > 3 then
        return nil
    end

    for _, child in ipairs(
        { parent:GetChildren() }
    ) do

        if child:IsObjectType("Button") then

            if child.GetText
                and StripColors(child:GetText()) == "Back" then

                return child

            end

            for _, region in ipairs(
                { child:GetRegions() }
            ) do

                if region:IsObjectType("FontString")
                    and StripColors(region:GetText()) == "Back" then

                    return child

                end

            end

        end

        local result =
            FindBack(
                child,
                depth + 1
            )

        if result then
            return result
        end

    end

end

function Q.AttachSettings(settingsPage)

    if not settingsPage then
        return
    end

    C_Timer.After(0, function()

        if settingsPage.NewCraftQuickSetupButton then
            return
        end

        local back =
            FindBack(
                settingsPage,
                0
            )

        if not back then
            return
        end

        local button = Button(

            settingsPage,

            "Quick Setup",

            0, 0,

            90,

            back:GetHeight(),

            Q.Open

        )

        button:ClearAllPoints()

        button:SetPoint(
            "RIGHT",
            back,
            "LEFT",
            -6,
            0
        )

        settingsPage.NewCraftQuickSetupButton =
            button

    end)

end

-- ============================================================
-- MANUAL SETUP COMMAND
-- ============================================================

SLASH_NEWCRAFTQUICKSETUP1201 =
    "/ncsetup"

SlashCmdList.NEWCRAFTQUICKSETUP120 =
    function()

        Q.Open()

    end

-- ============================================================
-- FIRST RUN EXPERIENCE
-- ============================================================

local events =
    CreateFrame("Frame")

events:RegisterEvent(
    "PLAYER_LOGIN"
)

events:RegisterEvent(
    "PLAYER_REGEN_ENABLED"
)

events:SetScript(

    "OnEvent",

    function(_, event)

        if event == "PLAYER_LOGIN" then

            C_Timer.After(2, function()

                if not SetupDB().completed then

                    Q.Open()

                end

            end)

        elseif event ==
            "PLAYER_REGEN_ENABLED" then

            if autoPending then

                autoPending = false

                Q.Open()

            end

        end

    end

)