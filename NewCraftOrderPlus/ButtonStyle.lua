local ADDON_NAME, NC = ...

-- NEWCRAFT+ - BUTTON STYLE v0.4.2



-- ================================================================
-- BUTTON COLORS
-- ================================================================

local styles = {

    yellow = {
        bg = {0.16, 0.13, 0.055},
        hover = {0.26, 0.21, 0.08},
        border = {0.945, 0.769, 0.059},
        text = {1, 0.84, 0.18}
    },

    green = {
        bg = {0.09, 0.20, 0.14},
        hover = {0.13, 0.30, 0.20},
        border = {0.33, 0.87, 0.53},
        text = {0.40, 1, 0.65}
    },

    gray = {
        bg = {0.13, 0.13, 0.15},
        hover = {0.13, 0.13, 0.15},
        border = {0.35, 0.35, 0.38},
        text = {0.75, 0.75, 0.75}
    }

}

local installed = {}
local updating = {}
local ticker

-- ================================================================
-- DETECT BUTTON STATE
-- ================================================================

local function GetState(r, g, b)

    if g > r * 1.2 and g > b * 1.2 then

        return "green"

    elseif r > 0.65 and g > 0.5 and b < 0.4 then

        return "yellow"

    end

    return "gray"

end

-- ================================================================
-- SET BUTTON ICON
-- ================================================================

local function SetIcon(icon, atlas, fallback)

    icon:SetTexture(nil)

    if atlas and C_Texture and C_Texture.GetAtlasInfo then

        local ok, info = pcall(
            C_Texture.GetAtlasInfo,
            atlas
        )

        if ok and info then

            icon:SetAtlas(atlas, false)
            icon:SetSize(16, 16)

            return

        end

    end

    icon:SetTexture(fallback)
    icon:SetSize(16, 16)

end

-- ================================================================
-- UPDATE BUTTON ICON
-- ================================================================

local function UpdateIcon(data, state)

    if data.iconState == state then
        return
    end

    data.iconState = state

    if state == "gray" then

        data.icon:Hide()

        return

    end

    if data.kind == "order" then

        if state == "green" then

            SetIcon(
                data.icon,
                nil,
                "Interface\\RaidFrame\\ReadyCheck-Ready"
            )

        else

            SetIcon(
                data.icon,
                "common-icon-add",
                "Interface\\Buttons\\UI-PlusButton-Up"
            )

        end

    else

        if state == "green" then

            SetIcon(
                data.icon,
                "common-icon-rotateright",
                "Interface\\RaidFrame\\ReadyCheck-Ready"
            )

        else

            SetIcon(
                data.icon,
                nil,
                "Interface\\Common\\UI-Searchbox-Icon"
            )

        end

    end

    data.icon:Show()

end

-- ================================================================
-- APPLY BUTTON STYLE
-- ================================================================

local function Paint(button)

    local data = installed[button]

    if not data or updating[button] then
        return
    end

    updating[button] = true

    local state = data.state
    local style = styles[state] or styles.gray

    local bg = data.hover and button:IsEnabled()
        and style.hover or style.bg

    button:SetBackdropColor(
        bg[1],
        bg[2],
        bg[3],
        1
    )

    button:SetBackdropBorderColor(
        style.border[1],
        style.border[2],
        style.border[3],
        1
    )

    button.Text:SetTextColor(
        style.text[1],
        style.text[2],
        style.text[3],
        1
    )

    UpdateIcon(data, state)

    updating[button] = nil

end

-- ================================================================
-- AUTOMATIC COLOR UPDATES
-- ================================================================

local function OnColorChanged(button, r, g, b)

    if updating[button] or not installed[button] then
        return
    end

    if type(r) ~= "number"
        or type(g) ~= "number"
        or type(b) ~= "number" then

        return

    end

    installed[button].state = GetState(r, g, b)

    Paint(button)

end

-- ================================================================
-- INSTALL BUTTON STYLE
-- ================================================================

local function InstallButton(button, kind)

    if not button or not button.Text then
        return false
    end

    if installed[button] then
        return true
    end

    if type(button.SetBackdropColor) ~= "function" then
        return false
    end

    local r, g, b = button:GetBackdropColor()

    -- ORIGINAL GAME FONT

    local font, size = button.Text:GetFont()

    if font then

        button.Text:SetFont(
            font,
            math.max(size or 12, 13),
            ""
        )

    end

    button.Text:SetShadowColor(0, 0, 0, 0)
    button.Text:SetShadowOffset(0, 0)

    -- CENTER TEXT

    button.Text:ClearAllPoints()

    button.Text:SetPoint(
        "CENTER",
        button,
        "CENTER",
        10,
        0
    )

    button.Text:SetWordWrap(false)

    -- BUTTON ICON

    local icon = button:CreateTexture(
        nil,
        "OVERLAY"
    )

    icon:SetSize(16, 16)

    icon:SetPoint(
        "RIGHT",
        button.Text,
        "LEFT",
        -5,
        0
    )

    installed[button] = {

        state = GetState(
            r or 0,
            g or 0,
            b or 0
        ),

        hover = false,

        icon = icon,

        kind = kind

    }

    -- AUTOMATIC STATE CHANGES

    hooksecurefunc(
        button,
        "SetBackdropColor",
        OnColorChanged
    )

    -- HOVER EFFECT

    button:HookScript(
        "OnEnter",
        function(self)

            installed[self].hover = true

            Paint(self)

        end
    )

    button:HookScript(
        "OnLeave",
        function(self)

            installed[self].hover = false

            Paint(self)

        end
    )

    button:HookScript(
        "OnHide",
        function(self)

            installed[self].hover = false

            Paint(self)

        end
    )

    -- LOCAL TEST WARNING IN TOOLTIP ONLY

    if kind == "order" then

        button:HookScript(
            "OnEnter",
            function()

                local root =
                    _G.ProfessionsCustomerOrdersFrame

                local form =
                    root and root.Form

                local id =
                    form
                    and form.order
                    and form.order.spellID

                if id and NC.GetCatalogEntry then

                    local entry, isTest =
                        NC.GetCatalogEntry(id)

                    if entry and isTest then

                        GameTooltip:AddLine(
                            "Local test entry - verify recipient and price!",
                            1,
                            0.45,
                            0.45,
                            true
                        )

                        GameTooltip:Show()

                    end

                end

            end
        )

    end

    Paint(button)

    return true

end

-- ================================================================
-- INTEGRATED PANEL LAYOUT SETTINGS
-- ================================================================

local PADDING = 14
local BUTTON_HEIGHT = 34
local BUTTON_GAP = 6
local BUTTON_TOP = 405
local BOTTOM_PADDING = 14

-- ================================================================
-- AUTOMATIC PANEL HEIGHT
-- ================================================================

local function UpdatePanelHeight(panel, track)

    local height =
        BUTTON_TOP +
        BUTTON_HEIGHT +
        BOTTOM_PADDING

    if track and track:IsShown() then

        height =
            height +
            BUTTON_GAP +
            BUTTON_HEIGHT

    end

    panel:SetHeight(height)

end

-- ================================================================
-- INTEGRATED PANEL LAYOUT
-- ================================================================

local function ApplyLayout(panel, order, track)

    if not panel or not order then
        return
    end

    -- REMOVE LOCAL TEST ENTRY / FOOTER

    if panel.Footer then

        panel.Footer:Hide()

    end

    -- SEPARATOR ABOVE ACTION BUTTONS

    if not panel.NewCraftActionSeparator then

        local line = panel:CreateTexture(
            nil,
            "ARTWORK"
        )

        line:SetColorTexture(
            0.40,
            0.33,
            0.10,
            1
        )

        line:SetHeight(1)

        line:SetPoint(
            "TOPLEFT",
            panel,
            "TOPLEFT",
            PADDING,
            -395
        )

        line:SetPoint(
            "TOPRIGHT",
            panel,
            "TOPRIGHT",
            -PADDING,
            -395
        )

        panel.NewCraftActionSeparator = line

    end

    -- PERSONAL ORDER BUTTON INSIDE MAIN PANEL

    order:ClearAllPoints()

    order:SetHeight(BUTTON_HEIGHT)

    order:SetPoint(
        "TOPLEFT",
        panel,
        "TOPLEFT",
        PADDING,
        -BUTTON_TOP
    )

    order:SetPoint(
        "TOPRIGHT",
        panel,
        "TOPRIGHT",
        -PADDING,
        -BUTTON_TOP
    )

    -- SMART SHOPPING BUTTON INSIDE MAIN PANEL

    if track then

        track:ClearAllPoints()

        track:SetHeight(BUTTON_HEIGHT)

        track:SetPoint(
            "TOPLEFT",
            order,
            "BOTTOMLEFT",
            0,
            -BUTTON_GAP
        )

        track:SetPoint(
            "TOPRIGHT",
            order,
            "BOTTOMRIGHT",
            0,
            -BUTTON_GAP
        )

        -- AUTOMATIC HEIGHT FOR CRAFT / RECRAFT

        if not track.NewCraftLayoutHooked then

            track:HookScript(
                "OnShow",
                function(self)

                    UpdatePanelHeight(
                        panel,
                        self
                    )

                end
            )

            track:HookScript(
                "OnHide",
                function(self)

                    UpdatePanelHeight(
                        panel,
                        self
                    )

                end
            )

            track.NewCraftLayoutHooked = true

        end

    end

    UpdatePanelHeight(
        panel,
        track
    )

end

-- ================================================================
-- FIND NEWCRAFT BUTTONS
-- ================================================================

local function Install()

    local panel =
        _G.NewCraftOrderPlusPanel

    local order =
        panel and panel.OrderButton

    local track =
        _G.NewCraftShoppingTrackButton

    local orderReady =
        InstallButton(order, "order")

    local trackReady =
        InstallButton(track, "track")

    ApplyLayout(
        panel,
        order,
        track
    )

    if orderReady and trackReady and ticker then

        ticker:Cancel()

        ticker = nil

    end

end

-- ================================================================
-- EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:SetScript(
    "OnEvent",
    function()

        ticker = C_Timer.NewTicker(
            0.5,
            Install
        )

        Install()

    end
)