local ADDON_NAME, NC = ...

local VERSION = NC.Config.Version

local D = {}
NC.CustomerDashboard = D

local S = NC.Shopping
local A = NC.Availability
local AH = NC.AuctionHouse

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local GRAY = "|cFF999999"
local RED = "|cFFFF6666"
local ORANGE = "|cFFFFB74D"
local R = "|r"

local ICON =
    "|TInterface\\MoneyFrame\\UI-GoldIcon:13:13:2:0|t"

local panel, pages, current, mini, ticker

local bound = {}

local shopPage, contactIndex = 1, 1

local Refresh, Discover, OpenPage

-- ================================================================
-- HELPERS
-- ================================================================

local function Print(s)
    print(GOLD .. "[NewCraft+] " .. R .. s)
end

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, a, b = pcall(fn, ...)

    if ok and not (issecretvalue and issecretvalue(a)) then
        return a, b
    end

end

local function Num(n)

    return type(n) == "number"
        and n == n
        and math.abs(n) < math.huge

end

-- ================================================================
-- SAVED VARIABLES
-- ================================================================

local function DB()

    NewCraftOrderPlusDB =
        NewCraftOrderPlusDB or {}

    local d = NewCraftOrderPlusDB

    d.dashboard92 = d.dashboard92 or {}

    d.dashboard92.positions =
        d.dashboard92.positions or {}

    d.controlCenter = d.controlCenter or {}
    d.history91 = d.history91 or {}

    if d.controlCenter.showMinimap == nil then
        d.controlCenter.showMinimap = true
    end

    if d.history91.alerts == nil then
        d.history91.alerts = true
    end

    if d.history91.sound == nil then
        d.history91.sound = true
    end

    return d.dashboard92, d.controlCenter, d.history91

end

-- ================================================================
-- MONEY
-- ================================================================

local function Money(n)

    if n == 0 then
        return "0 " .. ICON
    end

    return Safe(S and S.FormatMoney, n)
        or tostring(n / 10000) .. " G"

end

-- ================================================================
-- CUSTOMER STATISTICS
--
-- Read the existing Order History database.
-- Never modify existing orders.
-- ================================================================

local function Stats()

    local d = NewCraftOrderPlusDB.orderHistory90

    local guid = UnitGUID("player")

    local count, savings, active = 0, 0, 0

    for _, r in ipairs(d and d.records or {}) do

        if guid and r.characterGUID == guid then

            if r.status == "Completed" then

                count = count + 1

                if Num(r.standard) and Num(r.commission) then

                    savings = savings + math.max(
                        0,
                        r.standard - r.commission
                    )

                end

            elseif (
                r.status == "Pending"
                or r.status == "In progress"
            ) and (
                not Num(r.expectedEnd)
                or GetServerTime() < r.expectedEnd
            ) then

                active = active + 1

            end

        end

    end

    return count, savings, active

end

-- ================================================================
-- SAVED WINDOW POSITIONS
-- ================================================================

local windowNames = {

    "NewCraftCustomerDashboard",

    "NewCraftOrderHistory91Panel",

    "NewCraftOrderHistoryPanel",

    "NewCraftControlCenterFrame",

    "NewCraftNotificationsFrame",

    "NewCraftShoppingPanel",

    "NewCraftOrderPlusPanel"

}

-- ================================================================
-- SAVE WINDOW POSITION
--
-- Normalized coordinates support different UI scales.
-- ================================================================

local function SavePosition(name, f)

    local x, y = f:GetCenter()

    local left = UIParent:GetLeft()
    local bottom = UIParent:GetBottom()

    local w = UIParent:GetWidth()
    local h = UIParent:GetHeight()

    local fs = f:GetEffectiveScale()
    local us = UIParent:GetEffectiveScale()

    if not (
        Num(x)
        and Num(y)
        and Num(left)
        and Num(bottom)
        and w > 0
        and h > 0
        and fs > 0
        and us > 0
    ) then

        return

    end

    local d = DB()

    d.positions[name] = {

        x = math.max(
            0,
            math.min(1, (x * fs / us - left) / w)
        ),

        y = math.max(
            0,
            math.min(1, (y * fs / us - bottom) / h)
        )

    }

end

-- ================================================================
-- RESTORE WINDOW POSITION
-- ================================================================

local function RestorePosition(f, p)

    if type(p) ~= "table"
        or not Num(p.x)
        or not Num(p.y) then

        return

    end

    local ratio =
        UIParent:GetEffectiveScale()
        / f:GetEffectiveScale()

    f:ClearAllPoints()

    f:SetPoint(

        "CENTER",

        UIParent,

        "CENTER",

        (
            math.max(0, math.min(1, p.x)) - 0.5
        ) * UIParent:GetWidth() * ratio,

        (
            math.max(0, math.min(1, p.y)) - 0.5
        ) * UIParent:GetHeight() * ratio

    )

end

-- ================================================================
-- REGISTER MOVABLE WINDOW
-- ================================================================

local function BindWindow(name, f)

    if bound[name] and bound[name].frame == f then
        return
    end

    if f:GetNumPoints() == 0 then
        return
    end

    local state = {

        frame = f,

        defaults = {}

    }

    -- Preserve the original anchors.

    for i = 1, f:GetNumPoints() do

        local a, b, c, x, y = f:GetPoint(i)

        state.defaults[i] = {
            a, b, c, x or 0, y or 0
        }

    end

    bound[name] = state

    f:SetClampedToScreen(true)

    if f.SetDontSavePosition then
        f:SetDontSavePosition(true)
    end

    hooksecurefunc(

        f,

        "StartMoving",

        function()

            state.moving = true

        end

    )

    hooksecurefunc(

        f,

        "StopMovingOrSizing",

        function()

            if state.moving then

                state.moving = false

                SavePosition(name, f)

                f:SetUserPlaced(false)

            end

        end

    )

    f:HookScript(

        "OnHide",

        function()

            if state.moving then
                f:StopMovingOrSizing()
            end

        end

    )

    -- ============================================================
    -- MAIN CRAFTING PANEL DRAGGABLE HEADER
    -- ============================================================

    if name == "NewCraftOrderPlusPanel" then

        f:SetMovable(true)

        local header = CreateFrame(
            "Frame",
            nil,
            f
        )

        header:SetPoint(
            "TOPLEFT",
            f,
            "TOPLEFT",
            0,
            0
        )

        header:SetPoint(
            "TOPRIGHT",
            f,
            "TOPRIGHT",
            0,
            0
        )

        header:SetHeight(48)

        header:SetFrameLevel(
            f:GetFrameLevel() + 2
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

    end

    local d = DB()

    RestorePosition(
        f,
        d.positions[name]
    )

end

-- ================================================================
-- RESET ALL WINDOW POSITIONS
--
-- Does not clear orders, shopping lists or settings.
-- ================================================================

local function ResetPositions()

    local d, cc = DB()

    d.positions = {}

    cc.x, cc.y = nil, nil

    for name, state in pairs(bound) do

        local f = state.frame

        if state.moving then
            f:StopMovingOrSizing()
        end

        f:ClearAllPoints()

        if name == "NewCraftControlCenterFrame" then

            f:SetPoint(
                "CENTER",
                UIParent,
                "CENTER",
                0,
                0
            )

        else

            for _, p in ipairs(state.defaults) do

                f:SetPoint(
                    p[1],
                    p[2],
                    p[3],
                    p[4],
                    p[5]
                )

            end

        end

        f:SetUserPlaced(false)

    end

    d.positions = {}

    Print(
        "Window positions reset. History and settings unchanged."
    )

end

-- ================================================================
-- QUICK ACCESS - ORDER HISTORY
-- ================================================================

local function History()

    if NC.OrderHistory and NC.OrderHistory.Open then

        panel:Hide()

        NC.OrderHistory.Open()

        Discover()

    end

end

-- ================================================================
-- QUICK ACCESS - CONTROL CENTER
-- ================================================================

local function Control()

    if NC.ControlCenter and NC.ControlCenter.Toggle then

        local f = _G.NewCraftControlCenterFrame

        if not f or not f:IsShown() then
            NC.ControlCenter.Toggle()
        end

        Discover()

    end

end

-- ================================================================
-- QUICK ACCESS - NOTIFICATIONS
-- ================================================================

local function Notifications()

    if NC.Notifications and NC.Notifications.Open then

        NC.Notifications.Open()

        Discover()

    end

end

-- ================================================================
-- QUICK ACCESS - SMART SHOPPING
-- ================================================================

local function Shopping()

    if not Safe(S and S.GetTrackedRecipe) then

        Print(
            "Track a recipe in Crafting Orders first."
        )

        return

    end

    local auction = _G.AuctionHouseFrame

    if not auction or not auction:IsVisible() then

        Print(
            "Open the Auction House to use Smart Shopping."
        )

        return

    end

    if AH and AH.Refresh then

        AH.Refresh()

        panel:Hide()

        Discover()

    end

end

-- ================================================================
-- NEWCRAFT UI HELPERS
-- ================================================================

local function Backdrop(f, bg, edge)

    f:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    f:SetBackdropColor(
        bg[1], bg[2], bg[3], 0.98
    )

    f:SetBackdropBorderColor(
        edge[1], edge[2], edge[3], 1
    )

end

local goldEdge = {
    0.945, 0.769, 0.059
}

-- ================================================================
-- TEXT
-- ================================================================

local function Label(p, x, y, w, value, font)

    local t = p:CreateFontString(

        nil,

        "OVERLAY",

        font or "GameFontHighlightSmall"

    )

    t:SetPoint("TOPLEFT", x, y)

    t:SetWidth(w)

    t:SetJustifyH("LEFT")

    t:SetWordWrap(false)

    t:SetText(value or "")

    return t

end

-- ================================================================
-- BUTTON
-- ================================================================

local function Button(p, x, y, w, h, text, fn)

    local b = CreateFrame(

        "Button",

        nil,

        p,

        "BackdropTemplate"

    )

    b:SetSize(w, h)

    b:SetPoint("TOPLEFT", x, y)

    Backdrop(
        b,
        {0.16, 0.13, 0.055},
        goldEdge
    )

    b.Text = b:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontNormal"

    )

    b.Text:SetPoint("CENTER")

    b.Text:SetWidth(w - 8)

    b.Text:SetWordWrap(false)

    b.Text:SetText(text)

    b.Text:SetTextColor(
        1, 0.84, 0.18
    )

    b:SetScript("OnClick", fn)

    return b

end

-- ================================================================
-- STATISTIC TILE
-- ================================================================

local function Tile(p, x, y, title)

    local f = CreateFrame(

        "Frame",

        nil,

        p,

        "BackdropTemplate"

    )

    f:SetSize(164, 56)

    f:SetPoint("TOPLEFT", x, y)

    Backdrop(
        f,
        {0.09, 0.09, 0.11},
        {0.22, 0.22, 0.24}
    )

    Label(
        f,
        9, -8, 146,
        GRAY .. title .. R
    )

    return Label(

        f,

        9, -26, 146,

        "",

        "GameFontNormalLarge"

    )

end

-- ================================================================
-- QUICK ACCESS ROW
-- ================================================================

local function LinkRow(p, y, texture, title, desc, fn)

    local b = Button(
        p,
        0, y, 340, 48,
        "",
        fn
    )

    local icon = b:CreateTexture(
        nil,
        "ARTWORK"
    )

    icon:SetSize(28, 28)

    icon:SetPoint("LEFT", 10, 0)

    icon:SetTexture(texture)

    Label(

        b,

        48, -8, 270,

        GOLD .. title .. R,

        "GameFontNormal"

    )

    Label(

        b,

        48, -25, 270,

        GRAY .. desc .. R

    )

end

-- ================================================================
-- DASHBOARD PAGES
-- ================================================================

local function NewPage(name)

    local p = CreateFrame(
        "Frame",
        nil,
        panel
    )

    p:SetSize(340, 378)

    p:SetPoint(
        "TOPLEFT",
        panel,
        "TOPLEFT",
        14,
        -60
    )

    p:Hide()

    pages[name] = p

    return p

end

local function PageTitle(p, title)

    Label(

        p,

        0, -7, 230,

        GOLD .. title .. R,

        "GameFontNormalLarge"

    )

    Button(

        p,

        258, 0, 82, 25,

        "Back",

        function()
            OpenPage("home")
        end

    )

end

-- ================================================================
-- SETTINGS TOGGLE
-- ================================================================

local function Toggle(b, text, value)

    b.Text:SetText(

        text ..

        ": " ..

        (value and "ON" or "OFF")

    )

    if value then

        Backdrop(

            b,

            {0.07, 0.20, 0.13},

            {0.33, 0.87, 0.53}

        )

        b.Text:SetTextColor(
            0.40, 1, 0.65
        )

    else

        Backdrop(

            b,

            {0.12, 0.12, 0.14},

            {0.35, 0.35, 0.38}

        )

        b.Text:SetTextColor(
            0.75, 0.75, 0.75
        )

    end

end

-- ================================================================
-- BUILD CUSTOMER DASHBOARD
-- ================================================================

local function Build()

    if panel then
        return
    end

    panel = CreateFrame(

        "Frame",

        "NewCraftCustomerDashboard",

        UIParent,

        "BackdropTemplate"

    )

    panel:SetSize(368, 540)

    panel:SetScale(
        math.min(
            1,
            (UIParent:GetWidth() - 36) / 368,
            (UIParent:GetHeight() - 36) / 540
        )
    )

    -- NC_DEFAULT_DASHBOARD_LAYOUT_V1

    local uiHeight = UIParent:GetHeight()

    local ratio =
        UIParent:GetEffectiveScale()
        / panel:GetEffectiveScale()

    local panelHeight =
        panel:GetHeight() / ratio

    local topOffset = math.max(
        8,
        math.min(
            uiHeight * 0.208,
            uiHeight - panelHeight - 8
        )
    )

    panel:SetPoint(
        "TOPRIGHT",
        UIParent,
        "TOPRIGHT",
        -4 * ratio,
        -topOffset * ratio
    )

    panel:SetFrameStrata("DIALOG")

    panel:SetMovable(true)

    panel:SetClampedToScreen(true)

    panel:EnableMouse(true)

    Backdrop(
        panel,
        {0.035, 0.035, 0.05},
        goldEdge
    )

    -- ============================================================
    -- DRAGGABLE HEADER
    -- ============================================================

    local header = CreateFrame(
        "Frame",
        nil,
        panel
    )

    header:SetPoint("TOPLEFT")

    header:SetSize(330, 54)

    header:EnableMouse(true)

    header:RegisterForDrag("LeftButton")

    header:SetScript(

        "OnDragStart",

        function()
            panel:StartMoving()
        end

    )

    header:SetScript(

        "OnDragStop",

        function()
            panel:StopMovingOrSizing()
        end

    )

    local logo = header:CreateTexture(
        nil,
        "ARTWORK"
    )

    logo:SetSize(32, 32)

    logo:SetPoint("TOPLEFT", 14, -12)

    logo:SetTexture(136241)

    Label(

        header,

        54, -12, 270,

        GOLD .. "NewCraft+" .. R,

        "GameFontNormalLarge"

    )

    Label(

        header,

        54, -34, 270,

        GRAY .. "Customer Dashboard" .. R

    )

    -- ============================================================
    -- WHITE CLOSE BUTTON
    -- ============================================================

    local close = CreateFrame(
        "Button",
        nil,
        panel
    )

    close:SetSize(24, 24)

    close:SetPoint("TOPRIGHT", -6, -6)

    local x = close:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontNormalLarge"

    )

    x:SetPoint("CENTER")

    x:SetText("X")

    x:SetTextColor(1, 1, 1)

    close:SetScript(

        "OnClick",

        function()
            panel:Hide()
        end

    )

    pages = {}

    -- ============================================================
    -- HOME PAGE
    -- ============================================================

    -- COMMUNITY DASHBOARD 170

    local p = NewPage("home")

    p:SetHeight(416)

    p.portrait = p:CreateTexture(
        nil,
        "ARTWORK"
    )

    p.portrait:SetSize(44, 44)

    p.portrait:SetPoint("TOPLEFT", 0, 0)

    p.name = Label(

        p,

        54, -1, 286,

        "",

        "GameFontNormalLarge"

    )

    p.realm = Label(
        p,
        54, -21, 286,
        ""
    )

    p.customerRank = Label(
        p,
        54, -36, 286,
        GREEN .. "NewCraft Customer" .. R
    )

    p.count = Tile(
        p,
        0,
        -56,
        "COMPLETED CRAFTS"
    )

    p.savings = Tile(
        p,
        176,
        -56,
        "TOTAL SAVINGS"
    )

    p.active = Label(
        p,
        0, -120, 340,
        ""
    )

    -- COMMUNITY POSITION 166
    -- ============================================================
    -- COMMUNITY VISUAL POLISH 171
    -- ============================================================

    local communityButton = Button(

        p,

        0, -377, 340, 35,

        "",

        function()

            OpenPage("community")

        end

    )

    communityButton.Text:Hide()

    local communityIcon =
        communityButton:CreateTexture(
            nil,
            "ARTWORK"
        )

    communityIcon:SetSize(26, 26)

    communityIcon:SetPoint(

        "TOPLEFT",

        communityButton,

        "TOPLEFT",

        9, -4

    )

    communityIcon:SetTexture(

        "Interface\\AddOns\\NewCraftOrderPlus\\Media\\NCCommunity.tga"

    )

    local communityTitle = Label(

        communityButton,

        44, -5, 255,

        "",

        "GameFontNormal"

    )

    local communitySubtitle = Label(

        communityButton,

        44, -20, 260,

        "",

        "GameFontHighlightSmall"

    )

    local communityArrow =
        communityButton:CreateFontString(

            nil,

            "OVERLAY",

            "GameFontNormalLarge"

        )

    communityArrow:SetPoint(

        "RIGHT",

        communityButton,

        "RIGHT",

        -10, 0

    )

    local communityCheck =
        communityButton:CreateTexture(

            nil,

            "ARTWORK"

        )

    communityCheck:SetSize(16, 16)

    communityCheck:SetPoint(

        "RIGHT",

        communityButton,

        "RIGHT",

        -10, 0

    )

    communityCheck:SetTexture(

        "Interface\\AddOns\\NewCraftOrderPlus\\Media\\UIIcons143\\Check161.tga"

    )

    communityCheck:Hide()

    -- ============================================================
    -- MEMBERSHIP COLORS
    -- ============================================================

    local function PaintCommunityButton()

        local C = NC.Community

        local state = C.GetState()

        local hover =
            communityButton:IsMouseOver()

        if state == "CONNECTED" then

            communityButton:SetBackdropColor(

                hover and 0.09 or 0.045,

                hover and 0.19 or 0.12,

                hover and 0.13 or 0.08,

                1

            )

            communityButton:SetBackdropBorderColor(

                0.33, 0.93, 0.53, 1

            )

            communityIcon:SetVertexColor(

                0.33, 0.93, 0.53, 1

            )

        elseif state == "UNKNOWN" then

            communityButton:SetBackdropColor(

                hover and 0.12 or 0.075,

                hover and 0.12 or 0.075,

                hover and 0.14 or 0.09,

                1

            )

            communityButton:SetBackdropBorderColor(

                0.40, 0.40, 0.44, 1

            )

            communityIcon:SetVertexColor(

                0.65, 0.65, 0.65, 1

            )

        else

            communityButton:SetBackdropColor(

                hover and 0.20 or 0.13,

                hover and 0.16 or 0.10,

                hover and 0.06 or 0.035,

                1

            )

            communityButton:SetBackdropBorderColor(

                0.945, 0.769, 0.059, 1

            )

            communityIcon:SetVertexColor(

                1, 0.84, 0, 1

            )

        end

    end

    -- ============================================================
    -- UPDATE COMMUNITY CONTENT
    -- ============================================================

    local function UpdateCommunityButton()

        local C = NC.Community

        local state = C.GetState()

        if state == "CONNECTED" then

            communityTitle:SetText(

                GREEN ..
                "NewCraft Community" ..
                R

            )

            communitySubtitle:SetText(

                GRAY ..
                "Connected - Cross-Faction" ..
                R

            )

            communityArrow:Hide()

            communityCheck:SetVertexColor(

                0.33, 0.93, 0.53, 1

            )

            communityCheck:Show()

        elseif state == "UNKNOWN" then

            communityTitle:SetText(

                GRAY ..
                "NewCraft Community" ..
                R

            )

            communitySubtitle:SetText(

                GRAY ..
                "Checking membership..." ..
                R

            )

            communityCheck:Hide()

            communityArrow:SetText(
                GRAY .. ">" .. R
            )

            communityArrow:Show()

        else

            communityTitle:SetText(

                GOLD ..
                "Join NewCraft Community" ..
                R

            )

            communitySubtitle:SetText(

                GRAY ..
                "Cross-faction status & notifications" ..
                R

            )

            communityCheck:Hide()

            communityArrow:SetText(
                GOLD .. ">" .. R
            )

            communityArrow:Show()

        end

        PaintCommunityButton()

    end

    communityButton:HookScript(

        "OnEnter",

        PaintCommunityButton

    )

    communityButton:HookScript(

        "OnLeave",

        PaintCommunityButton

    )

    NC.Community.Bind(

        p,

        function()

            UpdateCommunityButton()

        end

    )

    Label(

        p,

        0, -144, 340,

        GOLD .. "QUICK ACCESS" .. R,

        "GameFontNormal"

    )

    LinkRow(

        p,

        -163,

        134939,

        "Order History",

        "Your orders and crafting statistics",

        History

    )

    LinkRow(

        p,

        -217,

        133785,

        "Smart Shopping",

        "View your tracked materials",

        function()
            OpenPage("shopping")
        end

    )

    LinkRow(

        p,

        -271,

        136241,

        "Crafter Availability",

        "Latest known service status",

        function()
            OpenPage("availability")
        end

    )

    LinkRow(

        p,

        -325,

        134063,

        "Settings",

        "Customize your NewCraft experience",

        function()
            OpenPage("settings")
        end

    )

    -- ============================================================
    -- SMART SHOPPING PAGE
    -- ============================================================



    -- ============================================================
    -- NEWCRAFT COMMUNITY PAGE
    -- ============================================================

    p = NewPage("community")

    PageTitle(p, "Community")

    local communityPage = p

    local C = NC.Community

    local communityStatus = Label(

        p,

        0, -49, 340,

        C.GetStatusText(),

        "GameFontNormalLarge"

    )

    Label(

        p,

        0, -81, 340,

        GOLD .. "NEWCRAFT COMMUNITY" .. R

    )

    local description = Label(

        p,

        0, -104, 340,

        GRAY ..

        "Connect across realms and factions." ..

        R

    )

    Label(

        p,

        0, -139, 340,

        GREEN .. "+ " .. R ..

        "Horde & Alliance support"

    )

    Label(

        p,

        0, -163, 340,

        GREEN .. "+ " .. R ..

        "Cross-realm communication"

    )

    Label(

        p,

        0, -187, 340,

        GREEN .. "+ " .. R ..

        "Live crafter availability"

    )

    Label(

        p,

        0, -211, 340,

        GREEN .. "+ " .. R ..

        "Order notifications"

    )

    local join = Button(

        p,

        0, -245, 340, 34,

        "Join Community",

        function()

            C.Open()

        end

    )

    Label(

        p,

        0, -293, 140,

        GRAY .. "INVITE CODE" .. R

    )

    local invite = C.CreateCodeBox(
        p,
        170
    )

    invite:SetPoint(

        "TOPRIGHT",

        p,

        "TOPRIGHT",

        0,

        -285

    )

    local info = Label(

        p,

        0, -326, 340,

        GRAY ..

        "Join on each character you use for crafting." ..

        R

    )

    info:SetWordWrap(true)

    C.Bind(

        communityPage,

        function()

            communityStatus:SetText(
                C.GetStatusText()
            )

            join.Text:SetText(

                C.IsConnected()

                and "Open Community"

                or "Join Community"

            )

        end

    )

    communityPage:HookScript(

        "OnHide",

        function()

            invite:ClearFocus()

        end

    )

    p = NewPage("shopping")

    PageTitle(p, "Smart Shopping")

    p.recipe = Label(

        p,

        0, -40, 340,

        "",

        "GameFontNormal"

    )

    p.progress = Label(
        p,
        0, -61, 340,
        ""
    )

    p.rows = {}

    for i = 1, 5 do

        local row = CreateFrame(

            "Frame",

            nil,

            p,

            "BackdropTemplate"

        )

        row:SetSize(340, 38)

        row:SetPoint(

            "TOPLEFT",

            0,

            -82 - (i - 1) * 42

        )

        Backdrop(

            row,

            {0.09, 0.09, 0.11},

            {0.18, 0.18, 0.20}

        )

        row.icon = row:CreateTexture(
            nil,
            "ARTWORK"
        )

        row.icon:SetSize(26, 26)

        row.icon:SetPoint("LEFT", 6, 0)

        row.name = Label(

            row,

            39, -5, 295,

            "",

            "GameFontNormalSmall"

        )

        row.quantity = Label(
            row,
            39, -20, 295,
            ""
        )

        p.rows[i] = row

    end

    p.prev = Button(

        p,

        0, -296, 75, 23,

        "Previous",

        function()

            shopPage = math.max(
                1,
                shopPage - 1
            )

            Refresh()

        end

    )

    p.next = Button(

        p,

        265, -296, 75, 23,

        "Next",

        function()

            shopPage = shopPage + 1

            Refresh()

        end

    )

    p.page = Label(
        p,
        85, -302, 170,
        ""
    )

    p.page:SetJustifyH("CENTER")

    Button(

        p,

        0, -335, 340, 30,

        "Open Smart Shopping",

        Shopping

    )

    -- ============================================================
    -- CRAFTER AVAILABILITY PAGE
    -- ============================================================

    p = NewPage("availability")

    PageTitle(p, "Crafter Availability")

    Label(

        p,

        0, -48, 340,

        GRAY .. "NEWCRAFT SERVICE STATUS" .. R

    )

    p.status = Label(

        p,

        0, -68, 340,

        "",

        "GameFontNormalLarge"

    )

    Label(

        p,

        0, -98, 340,

        GRAY ..
        "Status may be shared across crafter alts." ..
        R

    )

    Label(

        p,

        0, -116, 340,

        GRAY ..
        "Unknown does not mean offline." ..
        R

    )

    Label(

        p,

        0, -150, 340,

        GOLD .. "CRAFTER CONTACT" .. R,

        "GameFontNormal"

    )

    p.contact = Button(

        p,

        0, -171, 340, 32,

        "",

        function()

            contactIndex = contactIndex + 1

            Refresh()

        end

    )

    Button(

        p,

        0, -213, 340, 30,

        "Check Selected Contact",

        function()

            local contacts =
                Safe(NC.GetCatalogContacts) or {}

            local name = contacts[contactIndex]

            if name and SlashCmdList.NEWCRAFTSTATUS then

                SlashCmdList.NEWCRAFTSTATUS(
                    "check " .. name
                )

            end

        end

    )

    Label(

        p,

        0, -254, 340,

        GRAY ..
        "Click the contact name to cycle characters." ..
        R

    )

    Label(

        p,

        0, -272, 340,

        GRAY ..
        "Checks are manual; no new automatic requests." ..
        R

    )


-- ============================================================
    -- CENTRAL SETTINGS PAGE
    -- ============================================================

    p = NewPage("settings")

    if NC.QuickSetup120 then
        NC.QuickSetup120.AttachSettings(p)
    end



    PageTitle(p, "Settings")

    Label(

        p,

        0, -42, 340,

        GOLD .. "CUSTOMER NOTIFICATIONS" .. R

    )

    -- Order completed alerts.

    p.alerts = Button(

        p,

        0, -64, 340, 30,

        "",

        function()

            local _, _, h = DB()

            h.alerts = not h.alerts

            if not h.alerts
                and _G.NewCraftHistoryCompletedToast then

                _G.NewCraftHistoryCompletedToast:Hide()

            end

            Refresh()

        end

    )

    -- Notification sound.

    p.sound = Button(

        p,

        0, -102, 340, 30,

        "",

        function()

            local _, _, h = DB()

            h.sound = not h.sound

            Refresh()

        end

    )

    -- Test existing notifications.

    Button(

        p,

        0, -140, 340, 28,

        "Test Notification",

        function()

            if SlashCmdList.NEWCRAFTORDERHISTORY then

                SlashCmdList.NEWCRAFTORDERHISTORY(
                    "test"
                )

            end

        end

    )

    -- ============================================================
    -- INTERFACE SETTINGS
    -- ============================================================

    Label(

        p,

        0, -183, 340,

        GOLD .. "INTERFACE" .. R

    )

    p.minimap = Button(

        p,

        0, -205, 340, 30,

        "",

        function()

            local _, c = DB()

            c.showMinimap = not c.showMinimap

            Discover()

            Refresh()

        end

    )

    Button(

        p,

        0, -243, 340, 30,

        "Reset Window Positions",

        ResetPositions

    )

    -- NC_PATCH_NOTES_BUTTON

    Button(

        p,

        0, -280, 340, 24,

        "What's New",

        function()

            if NC.PatchNotes then

                NC.PatchNotes.Open()

            end

        end

    )

    -- ============================================================
    -- CRAFTER SETTINGS
    -- ============================================================


-- ============================================================
    -- FOOTER
    -- ============================================================

    Label(

        panel,

        14, -446, 340,

        GRAY ..

        "NewCraft+ v" ..

        VERSION ..

        "  |  Craft smarter. Pay less." ..

        R

    )

    -- Close with ESC.

    if UISpecialFrames then

        table.insert(

            UISpecialFrames,

            "NewCraftCustomerDashboard"

        )

    end

    panel:Hide()

end

-- ================================================================
-- REFRESH DASHBOARD
-- ================================================================

Refresh = function()

    if not panel or not panel:IsShown() then
        return
    end

    local _, cc, h = DB()

    local p = pages[current]

    -- ============================================================
    -- HOME
    -- ============================================================

    if current == "home" then

        local n, saved, active = Stats()

        p.name:SetText(

            GOLD ..

            (UnitName("player") or "Unknown") ..

            R

        )

        p.realm:SetText(

            GRAY ..

            GetRealmName() ..

            R

        )

        SetPortraitTexture(
            p.portrait,
            "player"
        )

        p.count:SetText(
            GOLD .. n .. R
        )

        p.savings:SetText(
            GREEN .. Money(saved) .. R
        )

        p.active:SetText(

            GRAY ..

            "Active orders: " ..

            R ..

            GOLD ..

            active ..

            R

        )

    -- ============================================================
    -- SETTINGS
    -- ============================================================

    elseif current == "settings" then

        Toggle(

            p.alerts,

            "Order Completed Alerts",

            h.alerts

        )

        Toggle(

            p.sound,

            "Notification Sound",

            h.sound

        )

        Toggle(

            p.minimap,

            "Show Minimap Button",

            cc.showMinimap

        )

    -- ============================================================
    -- CRAFTER AVAILABILITY
    -- ============================================================

    elseif current == "availability" then

        local contacts =
            Safe(NC.GetCatalogContacts) or {}

        contactIndex =

            #contacts > 0

            and ((contactIndex - 1) % #contacts + 1)

            or 1

        local name =
            contacts[contactIndex]

        local status =
            Safe(A and A.GetStatus, name)
            or "UNKNOWN"

        local color = ({

            ONLINE = GREEN,

            BUSY = GOLD,

            AWAY = ORANGE,

            OFFLINE = RED

        })[status] or GRAY

        p.status:SetText(
            color .. status .. R
        )

        p.contact.Text:SetText(
            name or "No crafter contacts"
        )

    -- ============================================================
    -- SHOPPING OVERVIEW
    -- ============================================================

    elseif current == "shopping" then

        local recipe =
            Safe(S and S.GetTrackedRecipe)

        local mats =
            recipe and recipe.materials or {}

        local total, done = #mats, 0

        for _, m in ipairs(mats) do

            if Safe(S.GetMissing, m) == 0 then
                done = done + 1
            end

        end

        local maxPage = math.max(

            1,

            math.ceil(total / 5)

        )

        shopPage = math.min(
            shopPage,
            maxPage
        )

        p.recipe:SetText(

            recipe

            and GOLD ..
                (recipe.name or "Tracked recipe") ..
                R

            or GRAY ..
                "No tracked recipe" ..
                R

        )

        p.progress:SetText(

            total > 0

            and (

                "Material collection: " ..

                (done == total and GREEN or GOLD) ..

                done ..

                "/" ..

                total ..

                R

            )

            or "Track materials in Crafting Orders first."

        )

        for i, row in ipairs(p.rows) do

            local m =
                mats[(shopPage - 1) * 5 + i]

            row:SetShown(m ~= nil)

            if m then

                local name, icon =
                    Safe(S.GetMaterialDisplay, m)

                row.icon:SetTexture(
                    icon or 134400
                )

                row.name:SetText(

                    GOLD ..

                    (name or m.name or "Material") ..

                    R

                )

                local missing =
                    Safe(S.GetMissing, m)

                row.quantity:SetText(

                    missing == 0

                    and GREEN ..
                        "Collected" ..
                        R

                    or Num(missing)

                    and RED ..
                        "Missing " ..
                        missing ..
                        R

                    or GRAY ..
                        "Unknown quantity" ..
                        R

                )

            end

        end

        p.page:SetText(
            shopPage .. " / " .. maxPage
        )

        p.prev:SetEnabled(
            shopPage > 1
        )

        p.prev:SetAlpha(
            shopPage > 1 and 1 or 0.45
        )

        p.next:SetEnabled(
            shopPage < maxPage
        )

        p.next:SetAlpha(
            shopPage < maxPage and 1 or 0.45
        )

    end

end

-- ================================================================
-- OPEN DASHBOARD PAGE
-- ================================================================

OpenPage = function(name)

    Build()

    current =
        pages[name] and name or "home"

    if current == "shopping" then
        shopPage = 1
    end

    for k, p in pairs(pages) do

        p:SetShown(k == current)

    end

    -- COMPLETION UI FIX 173

    panel:Show()

    Discover()

    Refresh()

    local V = NC.VisualIdentity

    if V and type(V.PrepareWindow) == "function" then

        V.PrepareWindow(panel)

    end

end

function D.OpenCommunity()

    OpenPage("community")

end

function D.Open()

    OpenPage("home")

end

function D.Toggle()

    if panel and panel:IsShown() then

        panel:Hide()

    else

        D.Open()

    end

end

-- ================================================================
-- MINIMAP BUTTON
--
-- Reuse the original Control Center minimap button.
-- No duplicate minimap icons.
-- ================================================================

local function MiniVisibility(b)

    local _, cc = DB()

    if cc.showMinimap then

        if not b:IsShown() then
            b:Show()
        end

    else

        if b:IsShown() then
            b:Hide()
        end

    end

    -- Status dot only for Crafter Mode.

    if b.Dot then

        local a =
            Safe(A and A.GetSettings)

        b.Dot:SetShown(

            a and a.enabled == true

            or false

        )

    end

end

-- ================================================================
-- INSTALL MINIMAP INTEGRATION
-- ================================================================

local function InstallMinimap()

    local b =
        _G.NewCraftControlMinimapButton

    if not b then
        return
    end

    if mini ~= b then

        mini = b

        b:RegisterForClicks(

            "LeftButtonUp",

            "RightButtonUp"

        )

        b:SetScript(

            "OnClick",

            function(_, mouse)

                if mouse == "RightButton" then

                    if NC.ControlCenter then

                        NC.ControlCenter.Toggle()

                        Discover()

                    end

                else

                    D.Toggle()

                end

            end

        )

        -- Tooltip.

        b:SetScript(

            "OnEnter",

            function(self)

                GameTooltip:SetOwner(
                    self,
                    "ANCHOR_LEFT"
                )

                GameTooltip:SetText(
                    "NewCraft+",
                    1,
                    0.82,
                    0
                )

                GameTooltip:AddLine(

                    "Left-click: Customer Dashboard",

                    1, 1, 1

                )


GameTooltip:Show()

            end

        )

        b:SetScript(

            "OnLeave",

            function()
                GameTooltip:Hide()
            end

        )

        -- Preserve existing Crafter Mode functionality.
        -- Correct visibility for normal customers.

        hooksecurefunc(

            b,

            "SetShown",

            function(self)

                MiniVisibility(self)

            end

        )

    end

    MiniVisibility(b)

end

-- ================================================================
-- DISCOVER EXISTING ADDON WINDOWS
--
-- Some windows are created only when first opened.
-- ================================================================

Discover = function()

    InstallMinimap()

    for _, name in ipairs(windowNames) do

        local f = _G[name]

        if f then

            BindWindow(name, f)

        end

    end

end

-- ================================================================
-- DASHBOARD COMMAND
-- ================================================================

SLASH_NEWCRAFTDASHBOARD1 =
    "/ncdashboard"

SlashCmdList.NEWCRAFTDASHBOARD =
    function()

        D.Toggle()

    end

-- ================================================================
-- MAIN NEWCRAFT COMMANDS
-- ================================================================

local previous =
    SlashCmdList.NEWCRAFTORDERPLUS

SlashCmdList.NEWCRAFTORDERPLUS =
    function(msg, ...)

        local cmd = (msg or "")

            :lower()

            :match("^%s*(.-)%s*$")

        if cmd == "dashboard"
            or cmd == "" then

            D.Open()

        elseif cmd == "settings" then

            OpenPage("settings")

        elseif cmd == "resetpositions" then

            ResetPositions()

        elseif cmd == "catalogstatus"
            or cmd == "catalog" then

            local pve, pvp =
                NC.GetCatalogCounts()

            Print(
                "Version: " .. VERSION
            )

            Print(
                "PvE recipes: " .. pve
            )

            Print(
                "PvP recipes: " .. pvp
            )

            Print(
                "Total recipes: " .. (pve + pvp)
            )

            Print(

                "Crafter contacts: " ..

                #NC.GetCatalogContacts()

            )

        elseif previous then

            previous(msg, ...)

        end

    end

-- ================================================================
-- SMART SHOPPING VERSION FOOTER
-- ================================================================

if AH and type(AH.Refresh) == "function" then

    hooksecurefunc(

        AH,

        "Refresh",

        function()

            local p =
                _G.NewCraftShoppingPanel

            if p and p.Footer then

                p.Footer:SetText(

                    GRAY ..

                    "NewCraft+ v" ..

                    VERSION ..

                    R

                )

            end

        end

    )

end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:SetScript(

    "OnEvent",

    function(self)

        self:UnregisterEvent("PLAYER_LOGIN")

        DB()



        C_Timer.After(

            0.5,

            function()



                Discover()

                -- NEWCRAFT CLEAN STARTUP

            end

        )

        -- Local UI updates only.
        -- No additional automatic server requests.

        ticker = C_Timer.NewTicker(

            0.5,

            function()

                Discover()

                Refresh()

            end

        )

    end

)