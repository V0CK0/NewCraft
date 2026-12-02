local ADDON_NAME, NC = ...

local P = {}
NC.PatchNotes = P

local releases = NC.PatchNotesData or {}
local version = NC.Config.Version

-- NC102_PRIVATE_TEST
-- Use release 1.0.2 for patch notes during testing.

if (version == "1.0.0" or version == "1.0.1")
    and releases[1]
    and releases[1].version == "1.0.2" then

    version = "1.0.2"

end

local GOLD = "|cFFF1C40F"
local GRAY = "|cFFAAAAAA"
local R = "|r"

local WHITE =
    "Interface\\Buttons\\WHITE8X8"

local MEDIA =
    "Interface\\AddOns\\" ..
    ADDON_NAME ..
    "\\Media\\"

local frame, page, currentShown

local pending = false
local loginReady = false
local watchedSetup

-- ================================================================
-- ACCOUNT-WIDE SETTINGS
-- ================================================================

local function DB()

    if type(NewCraftOrderPlusDB) ~= "table" then
        NewCraftOrderPlusDB = {}
    end

    local root = NewCraftOrderPlusDB

    if type(root.patchNotes) ~= "table" then
        root.patchNotes = {}
    end

    return root.patchNotes

end

local function CurrentIndex()

    for i, release in ipairs(releases) do

        if release.version == version then
            return i
        end

    end

end

local function CanAutoShow()

    local d = DB()

    return d.autoShow ~= false
        and d.lastSeenVersion ~= version
        and CurrentIndex() ~= nil

end

-- ================================================================
-- VISUAL HELPERS
-- ================================================================

local function Paint(f, r, g, b)

    f:SetBackdrop({

        bgFile = WHITE,

        edgeFile = WHITE,

        edgeSize = 1

    })

    f:SetBackdropColor(r, g, b, 1)

    f:SetBackdropBorderColor(
        241/255,
        196/255,
        15/255,
        1
    )

end

local function Text(parent, font, value)

    local t = parent:CreateFontString(
        nil,
        "OVERLAY",
        font
    )

    t:SetText(value or "")

    return t

end

local function Line(parent, y)

    local t = parent:CreateTexture(
        nil,
        "ARTWORK"
    )

    t:SetColorTexture(0.40, 0.32, 0.08, 1)

    t:SetHeight(1)

    t:SetPoint("TOPLEFT", 14, -y)

    t:SetPoint("TOPRIGHT", -14, -y)

end

local function Button(
    parent,
    w,
    h,
    label,
    action,
    primary
)

    local b = CreateFrame(
        "Button",
        nil,
        parent,
        "BackdropTemplate"
    )

    b:SetSize(w, h)

    if primary then

        Paint(
            b,
            241/255,
            196/255,
            15/255
        )

    else

        Paint(
            b,
            0.12,
            0.10,
            0.035
        )

    end

    local t = Text(
        b,
        "GameFontNormal",
        label
    )

    t:SetPoint("CENTER")

    if primary then

        -- Clean font without heavy outline or shadow.

        local font = GameFontNormal:GetFont()

        t:SetFont(
            font,
            14,
            ""
        )

        t:SetShadowColor(0, 0, 0, 0)

        t:SetShadowOffset(0, 0)

        t:SetTextColor(
            0.04,
            0.04,
            0.04
        )

    end

    b:SetScript("OnClick", action)

    b:SetScript("OnEnter", function(self)
        self:SetAlpha(0.85)
    end)

    b:SetScript("OnLeave", function(self)
        self:SetAlpha(1)
    end)

    return b

end

local function Enabled(button, enabled)

    button:SetEnabled(enabled)

    button:SetAlpha(
        enabled and 1 or 0.35
    )

end

-- ================================================================
-- RELEASE CONTENT
-- ================================================================

-- ================================================================
-- NC_COMPACT_PATCH_NOTES
-- ================================================================

local function ReleaseText(release)

    if not release then

        return GRAY ..
            "No patch notes are available for this version." ..
            R

    end

    local lines = {}

    local function AddSections(sections)

        for _, section in ipairs(sections or {}) do

            if #lines > 0 then

                lines[#lines+1] = ""

            end

            lines[#lines+1] =

                section.color ..

                section.title ..

                R

            for _, entry in ipairs(section.entries or {}) do

                local line =

                    section.color ..

                    "> " ..

                    R ..

                    "|cFFFFFFFF" ..

                    tostring(entry[1] or "") ..

                    R

                -- Optional description for future releases.

                if entry[2] and entry[2] ~= "" then

                    line = line ..

                        GRAY ..

                        " - " ..

                        entry[2] ..

                        R

                end

                lines[#lines+1] = line

            end

        end

    end

    AddSections(release.sections)



    return table.concat(lines, "\n")

end

local function Render()

    local release = releases[page]

    frame.Version:SetText(

        GOLD ..

        "Version " ..

        (release and release.version or version) ..

        R

    )

    frame.Subtitle:SetText(
        release and release.title or "Release notes"
    )

    frame.Intro:SetText(

        release and release.intro

        or "Welcome to smarter crafting."

    )

    frame.Body:SetText(
        ReleaseText(release)
    )

    frame.Child:SetHeight(

        math.max(

            1,

            math.ceil(
                frame.Body:GetStringHeight()
            ) + 8

        )

    )

    -- NC102 DYNAMIC PATCH NOTES HEIGHT

    local contentHeight =
        132 + frame.Child:GetHeight() + 75

    frame:SetHeight(
        math.max(
            280,
            math.min(430, contentHeight)
        )
    )

    frame.Scroll:UpdateScrollChildRect()

    frame.Scroll:SetVerticalScroll(0)

    local bar =

        frame.Scroll.ScrollBar

        or frame.Scroll.scrollBar

    if bar and bar.SetShown then

        bar:SetShown(

            frame.Scroll:GetVerticalScrollRange() > 1

        )

    end

    if release and release.version == version then

        currentShown = true

    end

end

-- ================================================================
-- CREATE PATCH NOTES WINDOW
-- ================================================================

local function Build()

    if frame then
        return
    end

    frame = CreateFrame(

        "Frame",

        "NewCraftPatchNotes",

        UIParent,

        "BackdropTemplate"

    )

    frame:SetSize(460, 430)

    frame:SetPoint("CENTER")

    frame:SetFrameStrata("DIALOG")

    frame:SetToplevel(true)

    frame:SetClampedToScreen(true)

    frame:EnableMouse(true)

    frame:SetMovable(true)

    Paint(
        frame,
        0.035,
        0.035,
        0.045
    )

    frame:Hide()

    -- ============================================================
    -- HEADER
    -- ============================================================

    local header = CreateFrame(
        "Frame",
        nil,
        frame
    )

    header:SetPoint("TOPLEFT")

    header:SetSize(416, 50)

    header:EnableMouse(true)

    header:RegisterForDrag("LeftButton")

    header:SetScript("OnDragStart", function()

        frame:StartMoving()

    end)

    header:SetScript("OnDragStop", function()

        frame:StopMovingOrSizing()

    end)

    local logo = header:CreateTexture(
        nil,
        "ARTWORK"
    )

    logo:SetSize(32, 32)

    logo:SetPoint("TOPLEFT", 14, -9)

    logo:SetTexture(
        MEDIA .. "NCLogo.tga"
    )

    local brand = Text(

        header,

        "GameFontNormalLarge",

        GOLD .. "NewCraft+" .. R

    )

    brand:SetPoint(
        "LEFT",
        logo,
        "RIGHT",
        8,
        0
    )

    local close = Button(

        frame,

        24, 24,

        "X",

        function()
            frame:Hide()
        end

    )

    close:SetPoint(
        "TOPRIGHT",
        -8,
        -8
    )

    Line(frame, 50)

    -- ============================================================
    -- RELEASE TITLE
    -- ============================================================

    local title = Text(

        frame,

        "GameFontNormalHuge",

        GOLD .. "WHAT'S NEW" .. R

    )

    title:SetPoint("TOP", 0, -56)

    frame.Version = Text(
        frame,
        "GameFontNormalLarge"
    )

    frame.Version:SetPoint(
        "TOP",
        0,
        -82
    )

    frame.Subtitle = Text(
        frame,
        "GameFontHighlightSmall"
    )

    frame.Subtitle:SetPoint(
        "TOP",
        0,
        -104
    )

    frame.Intro = Text(
        frame,
        "GameFontNormal"
    )

    frame.Intro:SetPoint(
        "TOP",
        0,
        -142
    )

    frame.Intro:SetWidth(424)

    frame.Intro:SetWordWrap(false)
    frame.Intro:Hide()

    Line(frame, 123)

    -- ============================================================
    -- SCROLLABLE RELEASE CONTENT
    -- ============================================================

    local scroll = CreateFrame(

        "ScrollFrame",

        nil,

        frame,

        "UIPanelScrollFrameTemplate"

    )

    scroll:SetPoint(
        "TOPLEFT",
        16,
        -132
    )

    scroll:SetPoint(
        "BOTTOMRIGHT",
        -34,
        75
    )

    local child = CreateFrame(
        "Frame",
        nil,
        scroll
    )

    child:SetSize(410, 1)

    scroll:SetScrollChild(child)

    frame.Scroll = scroll

    frame.Child = child

    frame.Body = Text(
        child,
        "GameFontHighlight"
    )

    frame.Body:SetPoint(
        "TOPLEFT",
        0,
        0
    )

    frame.Body:SetWidth(410)

    frame.Body:SetJustifyH("LEFT")

    frame.Body:SetJustifyV("TOP")

    frame.Body:SetWordWrap(true)

    frame.Body:SetSpacing(2)

    -- NC_PATCH_NOTES_FINAL_LAYOUT

    local footerLine =
        frame:CreateTexture(
            nil,
            "ARTWORK"
        )

    footerLine:SetColorTexture(
        0.40, 0.32, 0.08, 1
    )

    footerLine:SetHeight(1)

    footerLine:SetPoint(
        "BOTTOMLEFT",
        frame,
        "BOTTOMLEFT",
        14,
        73
    )

    footerLine:SetPoint(
        "BOTTOMRIGHT",
        frame,
        "BOTTOMRIGHT",
        -14,
        73
    )

    -- ============================================================
    -- AUTOMATIC PATCH NOTES SETTING
    -- ============================================================

    local check = CreateFrame(

        "CheckButton",

        nil,

        frame,

        "UICheckButtonTemplate"

    )

    check:SetSize(24, 24)

    check:SetPoint(
        "BOTTOMLEFT",
        12,
        43
    )

    local label = Text(

        frame,

        "GameFontHighlightSmall",

        "Show what's new after future updates"

    )

    label:SetPoint(
        "LEFT",
        check,
        "RIGHT",
        3,
        0
    )

    check:SetScript("OnClick", function(self)

        DB().autoShow =
            self:GetChecked() and true or false

    end)

    frame.Auto = check

    -- ============================================================
    -- CONFIRMATION
    -- ============================================================

    local done = Button(

        frame,

        432, 30,

        "Let's Get Crafting",

        function()

            frame:Hide()

        end,

        true

    )

    done:SetPoint(
        "BOTTOM",
        0,
        12
    )

    frame:SetScript("OnHide", function()

        if currentShown then

            DB().lastSeenVersion = version

        end

        currentShown = false

    end)

    -- Close with ESC.

    if type(UISpecialFrames) == "table" then

        table.insert(
            UISpecialFrames,
            "NewCraftPatchNotes"
        )

    end

end

-- ================================================================
-- OPEN PATCH NOTES
-- ================================================================

function P.Open(preview)

    if InCombatLockdown() then

        print(

            GOLD ..

            "[NewCraft+] " ..

            R ..

            "Open patch notes after combat."

        )

        return

    end

    Build()

    if frame:IsShown() then

        frame:Raise()

        return

    end

    currentShown = false

    page =
        (preview == "preview" and 1)
        or CurrentIndex()
        or 0

    frame:SetScale(

        math.min(

            1,

            (UIParent:GetWidth()-24)/460,

            (UIParent:GetHeight()-24)/430

        )

    )

    frame.Auto:SetChecked(
        DB().autoShow ~= false
    )

    frame:Show()

    Render()

    frame:Raise()

end

-- ================================================================
-- AUTOMATIC UPDATE DETECTION
-- ================================================================

local function TryAuto()

    if not loginReady or not CanAutoShow() then

        pending = false

        return

    end

    if InCombatLockdown() then

        pending = true

        return

    end

    -- Never overlap the first-run Quick Setup.

    local setup = _G.NewCraftQuickSetup120

    if setup and setup:IsShown() then

        if watchedSetup ~= setup then

            watchedSetup = setup

            setup:HookScript("OnHide", function()

                C_Timer.After(0, TryAuto)

            end)

        end

        pending = true

        return

    end

    pending = false

    P.Open()

end

-- ================================================================
-- SLASH COMMAND
-- ================================================================

SLASH_NEWCRAFTPATCHNOTES1 =
    "/ncpatchnotes"

SlashCmdList.NEWCRAFTPATCHNOTES = function(message)

    if message == "preview" then

        P.Open("preview")

    else

        P.Open()

    end

end

-- ================================================================
-- LOGIN AND COMBAT EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:RegisterEvent("PLAYER_REGEN_ENABLED")

events:SetScript("OnEvent", function(self, event)

    if event == "PLAYER_LOGIN" then

        self:UnregisterEvent("PLAYER_LOGIN")

        C_Timer.After(2.5, function()

            loginReady = true

            TryAuto()

        end)

    elseif event == "PLAYER_REGEN_ENABLED"
        and pending then

        C_Timer.After(0, TryAuto)

    end

end)