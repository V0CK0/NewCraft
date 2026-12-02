local ADDON_NAME, NC = ...

local M = {}

NC.NotificationPolish112 = M

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55EE88"
local GRAY = "|cFFAAAAAA"
local R = "|r"

local MEDIA =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\"

local frameNames = {

    "NewCraftNotificationsFrame",
    "NewCraftNotificationPopup",
    "NewCraftControlCenterFrame",
    "NewCraftCrafterTipBanner112"

}

local registered = {}
local resetHooked = false
local initialized = false
local crafterBanner

-- ============================================================
-- HELPERS
-- ============================================================

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, value = pcall(fn, ...)

    if not ok then
        return nil
    end

    if issecretvalue and issecretvalue(value) then
        return nil
    end

    return value

end

local function Print(message)

    print(
        GOLD ..
        "[NewCraft+] " ..
        R ..
        tostring(message)
    )

end

local function Number(value)

    if issecretvalue and issecretvalue(value) then
        return nil
    end

    if type(value) ~= "number" then
        return nil
    end

    return value

end

local function IsCrafter()

    local V = NC.VisualIdentity

    return V
        and Safe(V.IsCrafter) == true

end

local function Positions()

    NewCraftOrderPlusDB =
        NewCraftOrderPlusDB or {}

    local db = NewCraftOrderPlusDB

    db.dashboard92 =
        db.dashboard92 or {}

    db.dashboard92.positions =
        db.dashboard92.positions or {}

    return db.dashboard92.positions

end

local function ScaleRatio(frame)

    return frame:GetEffectiveScale()
        / UIParent:GetEffectiveScale()

end

local function Clamp(value, low, high)

    if low > high then
        return 0.5
    end

    return math.max(
        low,
        math.min(high, value)
    )

end

-- ============================================================
-- WINDOW POSITIONS
-- ============================================================

local function CurrentPosition(frame)

    local x, y = frame:GetCenter()

    local left = UIParent:GetLeft()
    local bottom = UIParent:GetBottom()

    local width = UIParent:GetWidth()
    local height = UIParent:GetHeight()

    if not x or not y
        or not left or not bottom
        or width <= 0
        or height <= 0 then

        return nil

    end

    local ratio = ScaleRatio(frame)

    return {

        x = (x * ratio - left) / width,

        y = (y * ratio - bottom) / height

    }

end

local function ClampPosition(frame, position)

    local width = UIParent:GetWidth()
    local height = UIParent:GetHeight()

    local ratio = ScaleRatio(frame)

    local halfWidth =
        frame:GetWidth() * ratio / 2 / width

    local halfHeight =
        frame:GetHeight() * ratio / 2 / height

    return {

        x = Clamp(
            position.x,
            halfWidth,
            1 - halfWidth
        ),

        y = Clamp(
            position.y,
            halfHeight,
            1 - halfHeight
        )

    }

end

local function ApplyPosition(frame, position)

    if not position
        or type(position.x) ~= "number"
        or type(position.y) ~= "number" then

        return

    end

    position = ClampPosition(
        frame,
        position
    )

    local current = CurrentPosition(frame)

    if current
        and math.abs(current.x - position.x) < 0.0001
        and math.abs(current.y - position.y) < 0.0001 then

        return

    end

    local ratio = ScaleRatio(frame)

    if ratio <= 0 then
        return
    end

    frame:ClearAllPoints()

    frame:SetPoint(

        "CENTER",

        UIParent,

        "CENTER",

        (position.x - 0.5)
            * UIParent:GetWidth()
            / ratio,

        (position.y - 0.5)
            * UIParent:GetHeight()
            / ratio

    )

end

local function Restore(frame)

    local name = frame:GetName()

    if not name then
        return
    end

    local position = Positions()[name]

    if position then

        ApplyPosition(
            frame,
            position
        )

    end

end

-- ============================================================
-- DRAGGABLE WINDOW HEADERS
-- ============================================================

local function RegisterWindow(frame)

    if not frame then
        return
    end

    local name = frame:GetName()

    if not name or registered[name] then
        return
    end

    frame:SetMovable(true)
    frame:SetClampedToScreen(true)

    if frame.SetDontSavePosition then
        frame:SetDontSavePosition(true)
    end

    local state = {

        frame = frame,

        dragging = false,

        default = CurrentPosition(frame)

    }

    registered[name] = state

    local header = CreateFrame(
        "Frame",
        nil,
        frame
    )

    header:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        0,
        0
    )

    header:SetPoint(
        "TOPRIGHT",
        frame,
        "TOPRIGHT",
        -36,
        0
    )

    header:SetHeight(40)

    header:SetFrameLevel(
        frame:GetFrameLevel() + 20
    )

    header:EnableMouse(true)

    header:RegisterForDrag(
        "LeftButton"
    )

    state.header = header

    local function StopDrag()

        if not state.dragging then
            return
        end

        state.dragging = false

        header:SetScript(
            "OnUpdate",
            nil
        )

        local position =
            CurrentPosition(frame)

        if position then

            Positions()[name] =
                ClampPosition(
                    frame,
                    position
                )

        end

        frame:SetUserPlaced(false)

    end

    header:SetScript(
        "OnDragStart",
        function()

            if InCombatLockdown() then
                return
            end

            local position =
                CurrentPosition(frame)

            if not position then
                return
            end

            local x, y =
                GetCursorPosition()

            state.dragging = true

            state.startX = x
            state.startY = y

            state.startPosition = position

            header:SetScript(

                "OnUpdate",

                function()

                    if not IsMouseButtonDown(
                        "LeftButton"
                    ) then

                        StopDrag()
                        return

                    end

                    if InCombatLockdown() then

                        StopDrag()
                        return

                    end

                    local cx, cy =
                        GetCursorPosition()

                    local scale =
                        UIParent:GetEffectiveScale()

                    local position = {

                        x =
                            state.startPosition.x
                            + (cx - state.startX)
                            / scale
                            / UIParent:GetWidth(),

                        y =
                            state.startPosition.y
                            + (cy - state.startY)
                            / scale
                            / UIParent:GetHeight()

                    }

                    position =
                        ClampPosition(
                            frame,
                            position
                        )

                    Positions()[name] =
                        position

                    ApplyPosition(
                        frame,
                        position
                    )

                end

            )

        end
    )

    header:SetScript(
        "OnDragStop",
        StopDrag
    )

    header:SetScript(
        "OnMouseUp",
        StopDrag
    )

    frame:HookScript(

        "OnHide",

        StopDrag

    )

    frame:HookScript(

        "OnShow",

        function(self)

            if not state.default then

                state.default =
                    CurrentPosition(self)

            end

            Restore(self)

            -- Position restored synchronously above.

        end

    )

    Restore(frame)

end

-- ============================================================
-- RESET WINDOW POSITIONS
-- ============================================================

function M.ResetPositions()

    local positions = Positions()

    for _, name in ipairs(frameNames) do

        positions[name] = nil

        local state = registered[name]

        if state and state.default then

            ApplyPosition(
                state.frame,
                state.default
            )

        end

    end

end

local function CleanText(text)

    if type(text) ~= "string" then
        return ""
    end

    return text
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")

end

local function FindResetButton(frame, depth)

    if not frame or depth > 12 then
        return nil
    end

    if frame:IsObjectType("Button") then

        local label = CleanText(
            Safe(frame.GetText, frame)
        )

        if label == "Reset Window Positions" then
            return frame
        end

        for _, region in ipairs(
            { frame:GetRegions() }
        ) do

            if region:IsObjectType("FontString") then

                local text = CleanText(
                    Safe(region.GetText, region)
                )

                if text == "Reset Window Positions" then
                    return frame
                end

            end

        end

    end

    for _, child in ipairs(
        { frame:GetChildren() }
    ) do

        local result =
            FindResetButton(child, depth + 1)

        if result then
            return result
        end

    end

end

local function HookResetButton()

    if resetHooked then
        return
    end

    local dashboard =
        _G.NewCraftCustomerDashboard

    if not dashboard
        or not dashboard:IsShown() then

        return

    end

    local button =
        FindResetButton(dashboard, 0)

    if not button then
        return
    end

    button:HookScript(

        "OnClick",

        function()

            C_Timer.After(
                0,
                M.ResetPositions
            )

        end

    )

    resetHooked = true

end

-- COMPLETION UI FIX 173

function M.PrepareWindow(frame)

    if not frame or InCombatLockdown() then
        return
    end

    RegisterWindow(frame)

    local state = registered[frame:GetName()]

    if not state or not state.dragging then
        Restore(frame)
    end

end

local function RefreshWindows()

    if InCombatLockdown() then
        return
    end

    for _, name in ipairs(frameNames) do

        local frame = _G[name]

        if frame then

            RegisterWindow(frame)

            if frame:IsShown() then
                Restore(frame)
            end

        end

    end

    HookResetButton()

end

-- ============================================================
-- HEART NOTIFICATION DESIGN
-- ============================================================

local function CreateBanner(name, y)

    local f = CreateFrame(

        "Frame",

        name,

        UIParent,

        "BackdropTemplate"

    )

    f:SetSize(390, 86)

    f:SetPoint(

        "TOP",

        UIParent,

        "TOP",

        0,

        y

    )

    f:SetFrameStrata("DIALOG")

    f:SetClampedToScreen(true)

    f:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    f:SetBackdropColor(
        0.018,
        0.018,
        0.025,
        0.98
    )

    f:SetBackdropBorderColor(
        241 / 255,
        196 / 255,
        15 / 255,
        1
    )

    f.Heart = f:CreateTexture(

        nil,

        "ARTWORK"

    )

    f.Heart:SetSize(44, 44)

    f.Heart:SetPoint(

        "LEFT",

        f,

        "LEFT",

        16,

        0

    )

    f.Heart:SetTexture(
        MEDIA .. "TipHeart.tga"
    )

    f.Title = f:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontNormalSmall"

    )

    f.Title:SetPoint(

        "TOPLEFT",

        f,

        "TOPLEFT",

        74,

        -12

    )

    f.Title:SetTextColor(
        1,
        0.82,
        0
    )

    f.Main = f:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontNormalLarge"

    )

    f.Main:SetPoint(

        "TOPLEFT",

        f,

        "TOPLEFT",

        74,

        -32

    )

    f.Main:SetWidth(302)

    f.Main:SetJustifyH("LEFT")

    f.Main:SetTextColor(
        0.33,
        0.93,
        0.53
    )

    f.Footer = f:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontHighlightSmall"

    )

    f.Footer:SetPoint(

        "TOPLEFT",

        f,

        "TOPLEFT",

        74,

        -58

    )

    f.Footer:SetWidth(302)

    f.Footer:SetJustifyH("LEFT")

    f.Footer:SetTextColor(
        0.66,
        0.66,
        0.66
    )

    -- FADE IN

    f.FadeIn =
        f:CreateAnimationGroup()

    local fadeIn =
        f.FadeIn:CreateAnimation("Alpha")

    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.25)

    f.FadeIn:SetScript(

        "OnFinished",

        function()

            f:SetAlpha(1)

        end

    )

    -- FADE OUT

    f.FadeOut =
        f:CreateAnimationGroup()

    local fadeOut =
        f.FadeOut:CreateAnimation("Alpha")

    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(0.35)

    f.FadeOut:SetScript(

        "OnFinished",

        function()

            f:Hide()

            f:SetAlpha(1)

        end

    )

    f.Serial = 0

    RegisterWindow(f)

    f:Hide()

    return f

end

local function ShowBanner(
    frame,
    title,
    main,
    footer
)

    frame.Serial =
        frame.Serial + 1

    local serial =
        frame.Serial

    frame.FadeIn:Stop()
    frame.FadeOut:Stop()

    frame.Title:SetText(title)
    frame.Main:SetText(main)
    frame.Footer:SetText(footer)

    frame:SetAlpha(1)

    frame:Show()

    Restore(frame)

    frame.FadeIn:Play()

    C_Timer.After(

        6,

        function()

            if serial ~= frame.Serial then
                return
            end

            frame.FadeOut:Play()

        end

    )

end

-- ============================================================
-- CRAFTER TIP NOTIFICATION
-- ============================================================

function M.ShowCrafter(record, test)

    if not IsCrafter() then
        return
    end

    local db =
        NewCraftOrderPlusDB.crafter111 or {}

    if test or db.tipAlerts ~= false then

        if not crafterBanner then

            crafterBanner = CreateBanner(

                "NewCraftCrafterTipBanner112",

                -110

            )

        end

        local copper =
            Number(record.amount) or 0

        local gold =
            copper / 10000

        local formatted

        if gold == math.floor(gold) then

            formatted =
                tostring(math.floor(gold))

        else

            formatted =
                string.format("%.2f", gold)

        end

        ShowBanner(

            crafterBanner,

            test
                and "NEWCRAFT+ - TEST TIP"
                or "NEWCRAFT+ - TIP RECEIVED",

            "+" .. formatted .. " Gold",

            test
                and "Preview only - no statistics changed."
                or (
                    "Received from " ..
                    tostring(record.customer)
                )

        )

    end

    if NC.CrafterImprovements
        and NC.CrafterImprovements.PlayTipSound then

        NC.CrafterImprovements.PlayTipSound()

    end

end

-- ============================================================
-- TEST AND RESET COMMANDS
-- ============================================================

SLASH_NEWCRAFTTIPTEST1121 =
    "/nctiptest"

SlashCmdList.NEWCRAFTTIPTEST112 =
    function()

        if type(SlashCmdList.NEWCRAFTSUMMARYV2) == "function" then

            SlashCmdList.NEWCRAFTSUMMARYV2("tip")

        end

    end

SLASH_NEWCRAFTWINDOWRESET1121 =
    "/ncresetwindows"

SlashCmdList.NEWCRAFTWINDOWRESET112 =
    function()

        M.ResetPositions()

        Print(
            "Notification positions reset."
        )

    end

-- ============================================================
-- INITIALIZATION
-- ============================================================

local function Initialize()

    if initialized then
        return
    end

    initialized = true

    local V = NC.VisualIdentity

    if V and type(V.Refresh) == "function" then

        hooksecurefunc(

            V,

            "Refresh",

            RefreshWindows

        )

    end

    C_Timer.NewTicker(

        1,

        RefreshWindows

    )

    RefreshWindows()

    -- NEWCRAFT CLEAN STARTUP

end

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:SetScript(

    "OnEvent",

    function(_, event, ...)

        if event == "PLAYER_LOGIN" then

            Initialize()

        end

    end

)