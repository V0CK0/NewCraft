local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- VISUAL IDENTITY & FINAL OPTIMIZATION v0.9.6
-- ================================================================

local VERSION = NC.Config.Version

local MEDIA =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\"

local LOGO = MEDIA .. "NCLogo"

local DISCORD =
    "https://discord.gg/Gke2YsTWcW"

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local GRAY = "|cFF999999"
local BLUE = "|cFF929CFF"
local WHITE = "|cFFFFFFFF"
local RESET = "|r"

local V = {}

NC.VisualIdentity = V
NC.Branding = V
NC.PalettePolish = V

local styled = {}
local scales = {}
local dashboardControls = {}
local buttonStyles = {}
local errors = {}

local discordPanel
local minimapButton
local notificationFrame
local notificationMoving = false
local visualTicker

local OWNER_CHARACTERS = {
    ["azeritesmage-drakthul"] = true
}

local WINDOW_NAMES = {
    "NewCraftOrderPlusPanel",
    "NewCraftShoppingPanel",
    "NewCraftCustomerDashboard",
    "NewCraftOrderHistory91Panel",
    "NewCraftOrderHistoryPanel",
    "NewCraftControlCenterFrame",
    "NewCraftNotificationsFrame",
    "NewCraftNotificationPopup",
    "NewCraftHistoryCompletedToast",
    "NewCraftDiscordPanel"
}

local QUICK_ICONS = {
    ["Order History"] = "NCHistory",
    ["Smart Shopping"] = "NCShopping",
    ["Crafter Availability"] = "NCAvailability",
    ["Settings"] = "NCSettings"
}

local GOLD_RGB = {241/255, 196/255, 15/255}
local DARK_RGB = {9/255, 9/255, 12/255}

-- ================================================================
-- LOGGING
-- ================================================================

local function Print(message)

    print(
        GOLD ..
        "[NewCraft+] " ..
        RESET ..
        tostring(message)
    )

end

local function SafeRun(key, callback, ...)

    local ok, result = pcall(callback, ...)

    if not ok then

        local message = tostring(result)

        if errors[key] ~= message then

            errors[key] = message

            Print(
                "|cFFFF6666" ..
                key ..
                ": " ..
                message ..
                RESET
            )

        end

        return false

    end

    errors[key] = nil

    return true, result

end

-- ================================================================
-- SAVED VARIABLES
--
-- Keep the existing v0.9.5 settings and v0.9.2 positions.
-- Never replace the complete addon database.
-- ================================================================

local function DB()

    if type(NewCraftOrderPlusDB) ~= "table" then
        NewCraftOrderPlusDB = {}
    end

    local db = NewCraftOrderPlusDB

    if type(db.visual95) ~= "table" then
        db.visual95 = {}
    end

    if type(db.dashboard92) ~= "table" then
        db.dashboard92 = {}
    end

    if type(db.dashboard92.positions) ~= "table" then
        db.dashboard92.positions = {}
    end

    local d = db.visual95

    if type(d.scale) ~= "number"
        or d.scale ~= d.scale then

        d.scale = 100

    end

    d.scale = math.max(
        75,
        math.min(125, d.scale)
    )

    return d, db.dashboard92.positions

end

-- ================================================================
-- CRAFTER ACCESS
-- ================================================================

local function NameKey(name)

    if type(name) ~= "string" then
        return ""
    end

    return name
        :gsub("%s+", "")
        :gsub("'", "")
        :gsub("’", "")
        :lower()

end

local cachedCrafterAccess

function V.IsCrafter()
    if NC.IsPrivateEdition ~= true then return false end

    if cachedCrafterAccess ~= nil then
        return cachedCrafterAccess
    end

    local name, realm = UnitFullName("player")

    if not name then
        return false
    end

    if not realm or realm == "" then
        realm = GetNormalizedRealmName()
    end

    if not realm or realm == "" then
        return false
    end

    local player = NameKey(name .. "-" .. realm)

    if OWNER_CHARACTERS[player] then

        cachedCrafterAccess = true

        return true

    end

    if type(NC.GetCatalogContacts) ~= "function" then
        return false
    end

    local ok, contacts = pcall(
        NC.GetCatalogContacts
    )

    if not ok or type(contacts) ~= "table" then
        return false
    end

    for _, contact in ipairs(contacts) do

        if NameKey(contact) == player then

            cachedCrafterAccess = true

            return true

        end

    end

    cachedCrafterAccess = false

    return false

end

local function Denied()

    Print("This feature is available to NewCraft crafters only.")

end

-- ================================================================
-- TEXT HELPERS
-- ================================================================

local function Plain(text)

    if type(text) ~= "string" then
        return ""
    end

    return text
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")

end

local function Text(parent, font, x, y, value)

    local label = parent:CreateFontString(
        nil,
        "OVERLAY",
        font or "GameFontHighlightSmall"
    )

    label:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        x,
        y
    )

    label:SetJustifyH("LEFT")

    label:SetText(value or "")

    return label

end

local function SetText(region, value)

    if region and region:GetText() ~= value then
        region:SetText(value)
    end

end

local function SetShown(frame, value)

    if not frame then
        return
    end

    value = value == true

    if frame:IsShown() ~= value then
        frame:SetShown(value)
    end

end

-- ================================================================
-- BACKDROP HELPERS
-- ================================================================

local function Backdrop(frame, bg, edge)

    frame:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    frame:SetBackdropColor(
        bg[1], bg[2], bg[3], 0.98
    )

    frame:SetBackdropBorderColor(
        edge[1], edge[2], edge[3], 1
    )

end

local function PaintBackground(frame, color, alpha)

    if not frame.SetBackdropColor then
        return
    end

    alpha = alpha or 1

    if frame.GetBackdropColor then

        local r,g,b,a = frame:GetBackdropColor()

        if r and
            math.abs(r - color[1]) < 0.001 and
            math.abs(g - color[2]) < 0.001 and
            math.abs(b - color[3]) < 0.001 and
            math.abs(a - alpha) < 0.001 then

            return

        end

    end

    frame:SetBackdropColor(
        color[1], color[2], color[3], alpha
    )

end

local function PaintBorder(frame, color, alpha)

    if not frame.SetBackdropBorderColor then
        return
    end

    alpha = alpha or 1

    if frame.GetBackdropBorderColor then

        local r,g,b,a =
            frame:GetBackdropBorderColor()

        if r and
            math.abs(r - color[1]) < 0.001 and
            math.abs(g - color[2]) < 0.001 and
            math.abs(b - color[3]) < 0.001 and
            math.abs(a - alpha) < 0.001 then

            return

        end

    end

    frame:SetBackdropBorderColor(
        color[1], color[2], color[3], alpha
    )

end

-- ================================================================
-- FIND EXISTING UI ELEMENTS
-- ================================================================

local function FindText(frame, value, depth)

    if not frame or depth < 0 then
        return nil
    end

    if frame.GetRegions then

        for _, region in ipairs({frame:GetRegions()}) do

            if region:GetObjectType() == "FontString"
                and Plain(region:GetText()) == value then

                return region

            end

        end

    end

    if depth > 0 and frame.GetChildren then

        for _, child in ipairs({frame:GetChildren()}) do

            local found = FindText(
                child,
                value,
                depth - 1
            )

            if found then
                return found
            end

        end

    end

end

local function FindTexture(frame, id)

    if not frame or not frame.GetRegions then
        return nil
    end

    for _, region in ipairs({frame:GetRegions()}) do

        if region:GetObjectType() == "Texture" then

            local fileID

            if region.GetTextureFileID then
                fileID = region:GetTextureFileID()
            end

            if region:GetTexture() == id
                or fileID == id then

                return region

            end

        end

    end

end

local function FindButton(frame, value)

    local label = FindText(frame, value, 4)

    if not label then
        return nil
    end

    local parent = label:GetParent()

    while parent and parent ~= frame do

        if parent:IsObjectType("Button") then
            return parent
        end

        parent = parent:GetParent()

    end

end

-- ================================================================
-- CUSTOM TEXTURES
-- ================================================================

local function ApplyTexture(region, path)

    if not region then
        return false
    end

    local current = region:GetTexture()

    if region.NCVisual96Path == path
        and (
            current == path
            or current == region.NCVisual96Texture
        ) then

        return true

    end

    local ok = region:SetTexture(path)

    if ok == false then

        region:SetTexture(current)

        return false

    end

    region:SetTexCoord(0,1,0,1)
    region:SetVertexColor(1,1,1,1)

    region.NCVisual96Path = path
    region.NCVisual96Texture = region:GetTexture()

    return true

end

local function CreateIcon(parent, path, size, x, y)

    local icon = parent:CreateTexture(
        nil,
        "ARTWORK"
    )

    icon:SetSize(size,size)

    icon:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        x,
        y
    )

    ApplyTexture(icon,path)

    return icon

end

-- ================================================================
-- HEADER LOGOS
-- ================================================================

local function MoveText(region, parent, x, y, width)

    if not region then
        return
    end

    region:ClearAllPoints()

    region:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        x,
        y
    )

    if width and width > 0 then

        region:SetWidth(width)
        region:SetWordWrap(false)

    end

end

local function Separator(parent, y)

    local line = parent:CreateTexture(
        nil,
        "ARTWORK"
    )

    line:SetPoint("TOPLEFT",14,y)
    line:SetPoint("TOPRIGHT",-14,y)
    line:SetHeight(1)

    line:SetColorTexture(
        0.40,0.33,0.10,1
    )

    return line

end

local function StandardHeader(
    frame,
    title,
    subtitle,
    separatorY
)

    if not title then
        return false
    end

    local parent = title:GetParent()

    local icon = frame.NCVisual96HeaderLogo
        or FindTexture(parent,136241)

    if not icon then

        icon = CreateIcon(
            parent,
            LOGO,
            34,
            12,
            -8
        )

    else

        ApplyTexture(icon,LOGO)

        icon:SetSize(34,34)

    end

    frame.NCVisual96HeaderLogo = icon

    MoveText(
        title,
        parent,
        54,
        -12,
        frame:GetWidth() - 90
    )

    if subtitle then

        MoveText(
            subtitle,
            subtitle:GetParent(),
            54,
            -35,
            frame:GetWidth() - 90
        )

    end

    if separatorY
        and not frame.NCVisual96HeaderLine then

        frame.NCVisual96HeaderLine =
            Separator(frame,separatorY)

    end

    return true

end

-- ================================================================
-- CLEAN FLAT BUTTONS
-- ================================================================

local function RemoveHighlight(button)

    if button.GetHighlightTexture then

        local highlight =
            button:GetHighlightTexture()

        if highlight and highlight:GetAlpha() ~= 0 then
            highlight:SetAlpha(0)
        end

    end

end

local function PaintButton(button)

    local style = buttonStyles[button]

    if not style then
        return
    end

    local hover = button:IsMouseOver()
        and button:IsEnabled()

    PaintBackground(
        button,
        hover and style.hover or style.normal,
        1
    )

    PaintBorder(
        button,
        style.edge,
        1
    )

    RemoveHighlight(button)

end

local function FlatButton(button, kind)

    if not button or not button.SetBackdropColor then
        return
    end

    if not buttonStyles[button] then

        local style

        if kind == "discord" then

            style = {
                normal = {0.095,0.105,0.18},
                hover = {0.14,0.15,0.24},
                edge = {0.345,0.396,0.949}
            }

        elseif kind == "notification" then

            style = {
                normal = {24/255,24/255,28/255},
                hover = {36/255,36/255,40/255},
                edge = GOLD_RGB
            }

        else

            style = {
                normal = {0.075,0.075,0.09},
                hover = {0.12,0.12,0.14},
                edge = {0.40,0.33,0.12}
            }

        end

        buttonStyles[button] = style

        button:HookScript("OnEnter",PaintButton)
        button:HookScript("OnLeave",PaintButton)

    end

    PaintButton(button)

end

local function Button(parent,x,y,w,h,label,callback)

    local button = CreateFrame(
        "Button",
        nil,
        parent,
        "BackdropTemplate"
    )

    button:SetSize(w,h)

    button:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        x,y
    )

    Backdrop(
        button,
        {0.075,0.075,0.09},
        {0.40,0.33,0.12}
    )

    button.Text = button:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )

    button.Text:SetPoint("CENTER")

    button.Text:SetText(label)

    button:SetScript("OnClick",callback)

    FlatButton(button)

    return button

end

-- ================================================================
-- VERSION FOOTERS
-- ================================================================

local function UpdateVersion(region)

    if not region
        or not region.GetText
        or not region.SetText then

        return

    end

    local old = region:GetText()

    if type(old) ~= "string" then
        return
    end

    local new = old:gsub(
        "NewCraft Order%+ v%d+%.%d+%.%d+",
        "NewCraft+ v" .. VERSION
    )

    if new ~= old then
        region:SetText(new)
    end

end

local function UpdateFooter(frame)

    UpdateVersion(frame.Footer)

    if frame.GetRegions then

        for _, region in ipairs({frame:GetRegions()}) do

            if region:GetObjectType() == "FontString" then
                UpdateVersion(region)
            end

        end

    end

end

-- ================================================================
-- WINDOW SCALING
-- ================================================================

local function RestoreNormalizedPosition(frame,p)

    if type(p) ~= "table"
        or type(p.x) ~= "number"
        or type(p.y) ~= "number" then

        return

    end

    local ratio =
        UIParent:GetEffectiveScale()
        / frame:GetEffectiveScale()

    frame:ClearAllPoints()

    frame:SetPoint(
        "CENTER",
        UIParent,
        "CENTER",
        (p.x - 0.5) * UIParent:GetWidth() * ratio,
        (p.y - 0.5) * UIParent:GetHeight() * ratio
    )

end

local function ApplyScale(name,frame)

    if name == "NewCraftHistoryCompletedToast" then
        return
    end

    local d, positions = DB()

    local state = scales[frame]

    if not state then

        state = {
            base = frame:GetScale(),
            moving = false
        }

        scales[frame] = state

        hooksecurefunc(frame,"StartMoving",function()
            state.moving = true
        end)

        hooksecurefunc(frame,"StopMovingOrSizing",function()
            state.moving = false
        end)

        frame:SetClampedToScreen(true)

    end

    if state.moving then
        return
    end

    local current = frame:GetScale()
    local effective = frame:GetEffectiveScale()

    if current <= 0 or effective <= 0 then
        return
    end

    local parentScale = effective / current
    local uiScale = UIParent:GetEffectiveScale()

    local maxWidth =
        (UIParent:GetWidth() - 36) *
        uiScale /
        (math.max(frame:GetWidth(),1) * parentScale)

    local maxHeight =
        (UIParent:GetHeight() - 36) *
        uiScale /
        (math.max(frame:GetHeight(),1) * parentScale)

    local target = math.min(
        state.base * d.scale / 100,
        maxWidth,
        maxHeight
    )

    if target <= 0 then
        return
    end

    if math.abs(current - target) > 0.001 then

        frame:SetScale(target)

        if positions[name] then

            RestoreNormalizedPosition(
                frame,
                positions[name]
            )

        end

    end

end

function V.SetScale(value)

    local d = DB()

    value = tonumber(value)

    if not value or value ~= value then
        return
    end

    d.scale = math.max(
        75,
        math.min(125,math.floor(value))
    )

    V.Refresh()

end

-- ================================================================
-- DISCORD WINDOW
-- ================================================================

function V.OpenDiscord()

    if not discordPanel then

        local p = CreateFrame(
            "Frame",
            "NewCraftDiscordPanel",
            UIParent,
            "BackdropTemplate"
        )

        discordPanel = p

        p:SetSize(390,218)
        p:SetPoint("CENTER")
        p:SetFrameStrata("DIALOG")
        p:SetClampedToScreen(true)
        p:SetMovable(true)
        p:EnableMouse(true)
        p:RegisterForDrag("LeftButton")

        p:SetScript("OnDragStart",p.StartMoving)
        p:SetScript("OnDragStop",p.StopMovingOrSizing)

        Backdrop(
            p,
            {0.045,0.045,0.065},
            {0.345,0.396,0.949}
        )

        CreateIcon(
            p,
            MEDIA .. "NCDiscord",
            32,14,-12
        )

        Text(
            p,
            "GameFontNormalLarge",
            54,-12,
            BLUE .. "Join NewCraft Discord" .. RESET
        )

        Text(
            p,
            nil,
            54,-35,
            GRAY .. "Community, support & giveaways" .. RESET
        )

        Separator(p,-58)

        Text(
            p,
            "GameFontHighlight",
            14,-72,
            "Copy the invitation and open it in your browser."
        )

        local edit = CreateFrame(
            "EditBox",
            nil,
            p,
            "InputBoxTemplate"
        )

        p.Invite = edit

        edit:SetSize(348,27)
        edit:SetPoint("TOPLEFT",20,-104)
        edit:SetAutoFocus(false)
        edit:SetText(DISCORD)

        edit:SetScript("OnTextChanged",function(self)

            if self:GetText() ~= DISCORD then

                self:SetText(DISCORD)
                self:HighlightText()

            end

        end)

        edit:SetScript("OnEscapePressed",function(self)

            self:ClearFocus()
            p:Hide()

        end)

        edit:SetScript("OnEnterPressed",function(self)
            self:ClearFocus()
        end)

        Text(
            p,
            nil,
            14,-140,
            GOLD .. "Press CTRL+C to copy the link." .. RESET
        )

        local selectLink = Button(
            p,
            14,-174,
            362,30,
            BLUE .. "Select Invitation Link" .. RESET,
            function()

                edit:SetFocus()
                edit:HighlightText()

            end
        )

        -- Apply Discord colors.

        buttonStyles[selectLink] = nil

        FlatButton(selectLink,"discord")

        local close = CreateFrame(
            "Button",
            nil,
            p
        )

        close:SetSize(24,24)
        close:SetPoint("TOPRIGHT",-6,-6)

        local x = close:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontNormalLarge"
        )

        x:SetPoint("CENTER")

        x:SetText(WHITE .. "X" .. RESET)

        close:SetScript("OnClick",function()
            p:Hide()
        end)

        p:SetScript("OnHide",function()
            edit:ClearFocus()
        end)

        if UISpecialFrames then

            table.insert(
                UISpecialFrames,
                "NewCraftDiscordPanel"
            )

        end

    end

    discordPanel:Show()

    ApplyScale(
        "NewCraftDiscordPanel",
        discordPanel
    )

    discordPanel.Invite:SetText(DISCORD)
    discordPanel.Invite:SetFocus()
    discordPanel.Invite:HighlightText()

end

-- ================================================================
-- DASHBOARD QUICK ACCESS
-- ================================================================

local function StyleQuickAccess(panel,data)

    data.quickButtons = data.quickButtons or {}

    for name, texture in pairs(QUICK_ICONS) do

        local button = data.quickButtons[name]

        if not button then

            button = FindButton(panel,name)

            if button then
                data.quickButtons[name] = button
            end

        end

        if button then

            local icon = button.NCVisual96QuickIcon

            if not icon then

                for _, region in ipairs({
                    button:GetRegions()
                }) do

                    if region:GetObjectType() == "Texture"
                        and region:GetDrawLayer() == "ARTWORK" then

                        local w,h = region:GetSize()

                        if w >= 20 and w <= 40
                            and h >= 20 and h <= 40 then

                            icon = region

                            button.NCVisual96QuickIcon =
                                region

                            break

                        end

                    end

                end

            end

            if icon then
                ApplyTexture(icon,MEDIA .. texture)
            end

            FlatButton(button)

        end

    end

end

-- ================================================================
-- CUSTOMER DASHBOARD CONTROLS
-- ================================================================

local function AddDashboardControls(panel)

    if dashboardControls[panel] then
        return dashboardControls[panel]
    end

    local data = {}

    dashboardControls[panel] = data

    panel:SetHeight(540)

    -- Footer.

    for _, region in ipairs({panel:GetRegions()}) do

        if region:GetObjectType() == "FontString" then

            local value = Plain(region:GetText())

            if value:find(
                "NewCraft+ v",
                1,
                true
            ) == 1 then

                region:ClearAllPoints()

                region:SetPoint(
                    "BOTTOMLEFT",
                    panel,
                    "BOTTOMLEFT",
                    14,
                    10
                )

                UpdateVersion(region)

            end

        end

    end

    -- Discord button.

    local discord = CreateFrame(
        "Button",
        nil,
        panel,
        "BackdropTemplate"
    )

    discord:SetSize(340,35)
    discord:SetPoint("BOTTOMLEFT",14,28)

    Backdrop(
        discord,
        {0.095,0.105,0.18},
        {0.345,0.396,0.949}
    )

    CreateIcon(
        discord,
        MEDIA .. "NCDiscord",
        26,9,-4
    )

    Text(
        discord,
        "GameFontNormal",
        44,-5,
        BLUE .. "Join NewCraft Discord" .. RESET
    )

    Text(
        discord,
        nil,
        44,-20,
        GRAY .. "Community, support & giveaways" .. RESET
    )

    local arrow = discord:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalLarge"
    )

    arrow:SetPoint("RIGHT",-10,0)

    arrow:SetText(BLUE .. ">" .. RESET)

    discord:SetScript(
        "OnClick",
        V.OpenDiscord
    )

    FlatButton(discord,"discord")

    data.discord = discord

    -- Window Scale.

    local scale = CreateFrame(
        "Frame",
        nil,
        panel
    )

    scale:SetSize(340,35)
    scale:SetPoint("BOTTOMLEFT",14,28)

    Text(
        scale,
        "GameFontNormalSmall",
        0,-12,
        GOLD .. "Window Scale" .. RESET
    )

    Button(
        scale,
        140,-3,
        36,28,
        "-",
        function()

            local d = DB()

            V.SetScale(d.scale - 5)

        end
    )

    data.scaleValue = Button(
        scale,
        182,-3,
        110,28,
        "100%",
        function()
            V.SetScale(100)
        end
    )

    data.scaleValue:HookScript("OnEnter",function(self)

        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")

        GameTooltip:SetText("Reset Window Scale")

        GameTooltip:AddLine(
            "Click to restore 100%.",
            1,1,1
        )

        GameTooltip:Show()

    end)

    data.scaleValue:HookScript("OnLeave",function()
        GameTooltip:Hide()
    end)

    Button(
        scale,
        304,-3,
        36,28,
        "+",
        function()

            local d = DB()

            V.SetScale(d.scale + 5)

        end
    )

    data.scale = scale

    data.homeLabel =
        FindText(panel,"QUICK ACCESS",3)

    data.settingsLabel =
        FindText(panel,"CUSTOMER NOTIFICATIONS",3)

    return data

end

-- ================================================================
-- HIDE CRAFTER SETTINGS FROM CUSTOMERS
-- ================================================================

local function HideCrafterSettings(panel,data)

    if V.IsCrafter() then
        return
    end

    if not data.adminHeading then

        data.adminHeading =
            FindText(panel,"CRAFTER SETTINGS",4)

    end

    if data.adminHeading then

        if data.adminHeading:GetAlpha() ~= 0 then
            data.adminHeading:SetAlpha(0)
        end

    end

    if not data.adminButtons then
        data.adminButtons = {}
    end

    for _, label in ipairs({
        "Control Center",
        "Notifications"
    }) do

        local button = data.adminButtons[label]

        if not button then

            button = FindButton(panel,label)

            if button then
                data.adminButtons[label] = button
            end

        end

        if button then

            if button:IsEnabled() then
                button:Disable()
            end

            if button:IsShown() then
                button:Hide()
            end

        end

    end

end

local function UpdateDashboard(panel)

    local data = AddDashboardControls(panel)

    local d = DB()

    if not data.homeLabel then

        data.homeLabel =
            FindText(panel,"QUICK ACCESS",3)

    end

    if not data.settingsLabel then

        data.settingsLabel =
            FindText(panel,"CUSTOMER NOTIFICATIONS",3)

    end

    local home =
        data.homeLabel
        and data.homeLabel:IsVisible()

    local settings =
        data.settingsLabel
        and data.settingsLabel:IsVisible()

    SetShown(data.discord,home == true)

    SetShown(data.scale,settings == true)

    SetText(
        data.scaleValue.Text,
        tostring(d.scale) .. "%"
    )

    if home then
        StyleQuickAccess(panel,data)
    end

    if settings then
        HideCrafterSettings(panel,data)
    end

end

-- ================================================================
-- CLEAN MINIMAP ICON
--
-- No background, border, status dot or golden glow.
-- ================================================================

local function MinimapTooltip(self)

    GameTooltip:SetOwner(
        self,
        "ANCHOR_LEFT"
    )

    GameTooltip:SetText(
        "NewCraft+",
        1,0.82,0
    )

    GameTooltip:AddLine(
        "Left-click: Open Customer Dashboard",
        1,1,1
    )

    GameTooltip:Show()

end

local function StyleMinimap()

    local button =
        _G.NewCraftControlMinimapButton

    if not button then
        return
    end

    if minimapButton ~= button then

        minimapButton = button

        local icon = FindTexture(button,136241)

        if not icon then

            icon = button:CreateTexture(
                nil,
                "ARTWORK"
            )

        end

        button.NCVisual96Logo = icon

        icon:ClearAllPoints()

        icon:SetPoint("TOPLEFT",1,-1)
        icon:SetPoint("BOTTOMRIGHT",-1,1)

        button:SetSize(34,34)

    end

    local icon = button.NCVisual96Logo

    ApplyTexture(icon,LOGO)

    if button.GetBackdrop
        and button:GetBackdrop() then

        PaintBackground(button,{0,0,0},0)
        PaintBorder(button,{0,0,0},0)

    end

    RemoveHighlight(button)

    if button.Dot
        and button.Dot:GetAlpha() ~= 0 then

        button.Dot:SetAlpha(0)

    end

    if button:GetScript("OnEnter") ~= MinimapTooltip then

        button:SetScript(
            "OnEnter",
            MinimapTooltip
        )

        button:SetScript("OnLeave",function()
            GameTooltip:Hide()
        end)

    end

    -- Preserve existing left click behavior.
    -- Right click is reserved for NewCraft crafters.

    local current = button:GetScript("OnClick")

    if current
        and current ~= button.NCVisual96Click then

        local previousClick = current

        local wrapper = function(self,mouseButton,...)

            if mouseButton == "RightButton" then

                if V.IsCrafter()
                    and NC.ControlCenter
                    and NC.ControlCenter.Toggle then

                    NC.ControlCenter.Toggle()

                end

                return

            end

            previousClick(self,mouseButton,...)

        end

        button.NCVisual96Click = wrapper

        button:SetScript("OnClick",wrapper)

    end

end

-- ================================================================
-- CUSTOMER NOTIFICATION POSITION
-- ================================================================

local function SaveNotificationPosition(frame)

    local _, positions = DB()

    local x,y = frame:GetCenter()

    local left = UIParent:GetLeft()
    local bottom = UIParent:GetBottom()

    local width = UIParent:GetWidth()
    local height = UIParent:GetHeight()

    if not x or not y
        or not left or not bottom
        or width <= 0 or height <= 0 then

        return

    end

    local ratio =
        frame:GetEffectiveScale()
        / UIParent:GetEffectiveScale()

    positions.NewCraftHistoryCompletedToast = {

        x = math.max(
            0,
            math.min(1,(x * ratio - left) / width)
        ),

        y = math.max(
            0,
            math.min(1,(y * ratio - bottom) / height)
        )

    }

end

local function PositionNotification(frame,force)

    if notificationMoving then
        return
    end

    local _, positions = DB()

    local saved =
        positions.NewCraftHistoryCompletedToast

    if type(saved) == "table" then

        if force
            or frame.NCVisual96Position ~= saved then

            RestoreNormalizedPosition(frame,saved)

            frame.NCVisual96Position = saved

        end

        return

    end

    frame.NCVisual96Position = nil

    -- NC_DEFAULT_NOTIFICATION_LAYOUT_V1

    local uiWidth =
        UIParent:GetWidth()

    local uiHeight =
        UIParent:GetHeight()

    local uiScale =
        UIParent:GetEffectiveScale()

    local frameScale =
        frame:GetEffectiveScale()

    if uiScale <= 0 or frameScale <= 0 then
        return
    end

    local ratio =
        uiScale / frameScale

    local frameWidth =
        frame:GetWidth() / ratio

    local frameHeight =
        frame:GetHeight() / ratio

    local map = _G.Minimap

    -- Fallback when no minimap position is available.

    local rightOffset =
        uiWidth * 0.11

    -- Place the notification to the left of the minimap.

    if map and map:IsVisible() then

        local mapLeft = map:GetLeft()
        local screenRight = UIParent:GetRight()

        if mapLeft and screenRight then

            local mapRatio =
                map:GetEffectiveScale() / uiScale

            rightOffset =
                screenRight -
                mapLeft * mapRatio +
                12

        end

    end

    -- Keep the entire notification on screen.

    rightOffset = math.max(
        8,
        math.min(
            rightOffset,
            uiWidth - frameWidth - 8
        )
    )

    local topOffset = math.max(
        8,
        math.min(
            uiHeight * 0.057,
            uiHeight - frameHeight - 8
        )
    )

    local targetX =
        -rightOffset * ratio

    local targetY =
        -topOffset * ratio

    local a,b,c,x,y =
        frame:GetPoint(1)

    -- Avoid unnecessary anchor updates.

    if frame:GetNumPoints() == 1
        and a == "TOPRIGHT"
        and b == UIParent
        and c == "TOPRIGHT"
        and math.abs((x or 0) - targetX) < 0.1
        and math.abs((y or 0) - targetY) < 0.1 then

        return

    end

    frame:ClearAllPoints()

    frame:SetPoint(
        "TOPRIGHT",
        UIParent,
        "TOPRIGHT",
        targetX,
        targetY
    )

end

-- ================================================================
-- CUSTOMER NOTIFICATION PALETTE
--
-- Merged from PalettePolish.lua.
-- No separate notification ticker.
-- ================================================================

local function PaintNotification(frame)

    PaintBackground(frame,DARK_RGB,0.98)

    PaintBorder(frame,GOLD_RGB,1)

    local title =
        frame.title or frame.Title

    if title then

        local current = title:GetText()

        if type(current) == "string" then

            SetText(
                title,
                GOLD .. Plain(current) .. RESET
            )

            local r,g,b,a = title:GetTextColor()

            if r ~= 1 or g ~= 1
                or b ~= 1 or a ~= 1 then

                title:SetTextColor(1,1,1,1)

            end

        end

    end

    local button = frame.NCVisual96HistoryButton

    if not button then

        button = FindButton(
            frame,
            "Open Order History"
        )

        frame.NCVisual96HistoryButton = button

    end

    if button then
        FlatButton(button,"notification")
    end

end

-- ================================================================
-- CUSTOMER NOTIFICATION INTEGRATION
-- ================================================================

local function StyleNotification(frame)

    if notificationFrame ~= frame then

        notificationFrame = frame

        frame:SetMovable(true)
        frame:SetClampedToScreen(true)

        if frame.SetDontSavePosition then
            frame:SetDontSavePosition(true)
        end

        local title =
            frame.title or frame.Title

        if title then

            frame.NCVisual96HeaderLogo =
                CreateIcon(
                    frame,
                    LOGO,
                    28,
                    10,
                    -5
                )

            MoveText(
                title,
                frame,
                46,
                -12,
                frame:GetWidth() - 86
            )

        end

        local header = CreateFrame(
            "Frame",
            nil,
            frame
        )

        header:SetPoint("TOPLEFT")

        header:SetSize(
            frame:GetWidth() - 34,
            32
        )

        header:EnableMouse(true)

        header:RegisterForDrag("LeftButton")

        header:SetScript("OnDragStart",function()

            notificationMoving = true

            frame:StartMoving()

        end)

        header:SetScript("OnDragStop",function()

            frame:StopMovingOrSizing()

            notificationMoving = false

            SaveNotificationPosition(frame)

            frame:SetUserPlaced(false)

        end)

        frame:HookScript("OnHide",function()

            if notificationMoving then

                frame:StopMovingOrSizing()

                notificationMoving = false

                SaveNotificationPosition(frame)

                frame:SetUserPlaced(false)

            end

        end)

        frame:HookScript("OnShow",function(self)

            SafeRun(

                "Notification position",

                PositionNotification,

                self,

                true

            )

            SafeRun(

                "Notification palette",

                PaintNotification,

                self

            )

        end)

        PositionNotification(frame,true)

    else

        PositionNotification(frame,false)

    end

    PaintNotification(frame)

end

-- ================================================================
-- INDIVIDUAL WINDOW STYLING
-- ================================================================

local function StyleWindow(name,frame)

    if (
        name == "NewCraftControlCenterFrame"
        or name == "NewCraftNotificationsFrame"
    ) and not V.IsCrafter() then

        frame:Hide()

        return

    end

    if name == "NewCraftOrderPlusPanel" then

        if frame.Logo then
            ApplyTexture(frame.Logo,LOGO)
        end

        if frame.NewCraftActionSeparator then

            if frame.NewCraftActionSeparator:GetAlpha() ~= 0 then

                frame.NewCraftActionSeparator:SetAlpha(0)

            end

        end

    end

    if not styled[frame] then

        local success = true

        if name == "NewCraftShoppingPanel" then

            success = StandardHeader(
                frame,
                frame.Title,
                frame.RecipeName,
                -55
            )

        elseif name == "NewCraftOrderHistory91Panel"
            or name == "NewCraftOrderHistoryPanel" then

            success = StandardHeader(
                frame,
                FindText(
                    frame,
                    "NewCraft Order History",
                    1
                ),
                FindText(
                    frame,
                    "Your personal crafting statistics",
                    1
                ),
                -49
            )

        elseif name == "NewCraftCustomerDashboard" then

            success = StandardHeader(
                frame,
                FindText(
                    frame,
                    "NewCraft+",
                    2
                ),
                FindText(
                    frame,
                    "Customer Dashboard",
                    2
                ),
                -54
            )

        elseif name == "NewCraftControlCenterFrame" then

            success = StandardHeader(
                frame,
                FindText(
                    frame,
                    "NewCraft+ Control Center",
                    2
                ),
                FindText(
                    frame,
                    "Crafter administration",
                    2
                )
            )

        elseif name == "NewCraftNotificationsFrame"
            or name == "NewCraftNotificationPopup" then

            success = StandardHeader(
                frame,
                frame.Title,
                nil
            )

        end

        if success then
            styled[frame] = true
        end

    end

    if frame.NCVisual96HeaderLogo then

        ApplyTexture(
            frame.NCVisual96HeaderLogo,
            LOGO
        )

    end

    if name == "NewCraftCustomerDashboard" then
        UpdateDashboard(frame)
    end

    if name == "NewCraftHistoryCompletedToast" then

        StyleNotification(frame)

    else

        ApplyScale(name,frame)

    end

    UpdateFooter(frame)

end

-- ================================================================
-- OPTIMIZED VISUAL REFRESH
--
-- One shared visual ticker.
-- Only visible windows are updated.
-- No additional auction or crafting server requests.
-- ================================================================

-- COMPLETION UI FIX 173
-- Apply final styling during the original opening call.

function V.PrepareWindow(frame)

    if not frame then
        return false
    end

    if InCombatLockdown
        and InCombatLockdown() then

        return false

    end

    local name = frame:GetName()

    if not name then
        return false
    end

    return SafeRun(

        name,

        StyleWindow,

        name,

        frame

    )

end

function V.Refresh()

    if InCombatLockdown
        and InCombatLockdown() then

        return

    end



    SafeRun(
        "Minimap",
        StyleMinimap
    )

    for _, name in ipairs(WINDOW_NAMES) do

        local frame = _G[name]

        if frame and frame:IsVisible() then

            SafeRun(
                name,
                StyleWindow,
                name,
                frame
            )

        end

    end

end

-- ================================================================
-- RESTRICT ADMINISTRATION ENTRY POINTS
-- ================================================================

local function RestrictSlashCommand(name)

    local previous = SlashCmdList[name]

    if type(previous) ~= "function" then
        return
    end

    SlashCmdList[name] = function(...)

        if not V.IsCrafter() then

            Denied()

            return

        end

        return previous(...)

    end

end

local function RestrictAdministration()

    if V.AdministrationRestricted then
        return
    end

    V.AdministrationRestricted = true

    RestrictSlashCommand("NEWCRAFTADMIN")
    RestrictSlashCommand("NEWCRAFTNOTIFY")

    local CC = NC.ControlCenter

    if CC and type(CC.Toggle) == "function" then

        local previous = CC.Toggle

        CC.Toggle = function(...)

            if not V.IsCrafter() then

                Denied()

                return

            end

            return previous(...)

        end

    end

    local N = NC.Notifications

    if N and type(N.Open) == "function" then

        local previous = N.Open

        N.Open = function(...)

            if not V.IsCrafter() then

                Denied()

                return

            end

            return previous(...)

        end

    end

end

-- ================================================================
-- DISCORD COMMAND
-- ================================================================

SLASH_NEWCRAFTDISCORD1 = "/ncdiscord"

SlashCmdList.NEWCRAFTDISCORD = function()
    V.OpenDiscord()
end

-- ================================================================
-- VISUAL DIAGNOSTICS
-- ================================================================

SLASH_NEWCRAFTPALETTE1 = "/ncpalette"

SlashCmdList.NEWCRAFTPALETTE = function()

    V.Refresh()

    Print(
        GREEN ..
        "Visual palette v" ..
        VERSION ..
        " active." ..
        RESET
    )

    Print(
        "Customer notification: " ..
        (
            _G.NewCraftHistoryCompletedToast
            and "FOUND"
            or "NOT CREATED"
        )
    )

end

-- ================================================================
-- MAIN SLASH COMMAND
-- ================================================================

local previous =
    SlashCmdList.NEWCRAFTORDERPLUS

SlashCmdList.NEWCRAFTORDERPLUS = function(message,...)

    local cmd,args = (message or "")
        :match("^%s*(%S*)%s*(.-)%s*$")

    cmd = (cmd or ""):lower()

    if cmd == "discord" then

        V.OpenDiscord()

    elseif cmd == "admin"
        or cmd == "notifications" then

        if not V.IsCrafter() then

            Denied()

        elseif previous then

            previous(message,...)

        end

    elseif cmd == "scale" then

        local value = tonumber(args)

        if args == "reset" then

            V.SetScale(100)

        elseif value then

            V.SetScale(value)

        else

            local d = DB()

            Print("Window Scale: " .. d.scale .. "%")
            Print("Usage: /nco scale 75-125")

        end

    elseif cmd == "resetnotification" then

        local _, positions = DB()

        positions.NewCraftHistoryCompletedToast = nil

        if notificationFrame then

            PositionNotification(
                notificationFrame,
                true
            )

        end

        Print("Customer notification position reset.")

    elseif cmd == "branding"
        or cmd == "visual" then

        V.Refresh()

        Print(
            GREEN ..
            "Visual Identity v" ..
            VERSION ..
            " active." ..
            RESET
        )

    elseif cmd == "compact"
        or cmd == "expanded"
        or cmd == "checks" then

        Print(
            "Order Protection is available in the order status tooltip."
        )

    elseif cmd == "catalogstatus"
        or cmd == "catalog" then

        local pve,pvp = NC.GetCatalogCounts()

        Print("Version: " .. VERSION)
        Print("PvE recipes: " .. pve)
        Print("PvP recipes: " .. pvp)
        Print("Total recipes: " .. (pve + pvp))

        Print(
            "Crafter contacts: " ..
            #NC.GetCatalogContacts()
        )

    elseif cmd == "optimization" then

        Print("Version: " .. VERSION)

        Print(
            "Crafter access: " ..
            (
                V.IsCrafter()
                and "AUTHORIZED"
                or "CUSTOMER"
            )
        )

        Print(
            "Visual ticker: " ..
            (
                visualTicker
                and "ACTIVE (0.5 s)"
                or "NOT STARTED"
            )
        )

        Print("Palette: integrated")

        Print(
            "Minimap: " ..
            (
                _G.NewCraftControlMinimapButton
                and "FOUND"
                or "NOT CREATED"
            )
        )

        Print(
            "Window Scale: " ..
            DB().scale ..
            "%"
        )

        Print(
            "Saved history and settings: not modified by optimization."
        )

    elseif previous then

        previous(message,...)

    end

end

-- ================================================================
-- SMART SHOPPING FOOTER INTEGRATION
-- ================================================================

if NC.AuctionHouse
    and type(NC.AuctionHouse.Refresh) == "function" then

    hooksecurefunc(
        NC.AuctionHouse,
        "Refresh",
        function()

            local frame =
                _G.NewCraftShoppingPanel

            if frame and frame:IsShown() then
                UpdateFooter(frame)
            end

        end
    )

end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")

events:SetScript("OnEvent",function(self,event)

    if event == "PLAYER_REGEN_ENABLED" then

        V.Refresh()

        return

    end

    if event ~= "PLAYER_LOGIN" then
        return
    end

    self:UnregisterEvent("PLAYER_LOGIN")

    DB()



    cachedCrafterAccess = nil

    C_Timer.After(1.5,function()

        SafeRun(
            "Crafter access",
            RestrictAdministration
        )

        V.Refresh()

        local pve,pvp = NC.GetCatalogCounts()

        -- NEWCRAFT CLEAN STARTUP

        Print("|cFFFFFFFFWelcome to smarter crafting.|r")
        Print("|cFFFFFFFFType |cFFF1C40F/ncdashboard|cFFFFFFFF to discover all features.|r")

    end)

    -- Never create two visual tickers.

    if visualTicker then
        visualTicker:Cancel()
    end

    visualTicker = C_Timer.NewTicker(
        0.5,
        V.Refresh
    )

end)