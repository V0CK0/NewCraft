local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- CRAFTING APPEARANCE v0.9.7
--
-- Variant C:
-- Dark buttons
-- White minimalist icons
-- Gold labels
-- Green confirmation states
--
-- Shared by Catalog and Universal Crafting panels.
-- ================================================================

local P = {}

NC.CraftingAppearance = P

local V = NC.VisualIdentity

local cache = setmetatable({}, {
    __mode = "k"
})

local lastError

-- ================================================================
-- NEWCRAFT COLOR PALETTE
-- ================================================================

local styles = {

    normal = {

        bg = {
            20/255,
            20/255,
            23/255
        },

        hover = {
            34/255,
            34/255,
            38/255
        },

        border = {
            241/255,
            196/255,
            15/255
        },

        text = {
            241/255,
            196/255,
            15/255
        },

        icon = {
            1, 1, 1
        }

    },

    green = {

        bg = {
            16/255,
            48/255,
            32/255
        },

        hover = {
            22/255,
            60/255,
            40/255
        },

        border = {
            85/255,
            221/255,
            136/255
        },

        text = {
            85/255,
            221/255,
            136/255
        },

        icon = {
            85/255,
            221/255,
            136/255
        }

    },

    gray = {

        bg = {
            30/255,
            30/255,
            34/255
        },

        hover = {
            30/255,
            30/255,
            34/255
        },

        border = {
            0.35,
            0.35,
            0.38
        },

        text = {
            0.70,
            0.70,
            0.72
        },

        icon = {
            0.65,
            0.65,
            0.67
        }

    }

}

-- ================================================================
-- MINIMALIST VECTOR ICONS
--
-- No external textures.
-- No shadows.
-- No gradients.
-- ================================================================

local shapes = {

    wrench = {

        {1,1,-6,-6},
        {-6,-6,-4,-8},
        {-4,-8,3,-1},
        {3,-1,6,0},
        {6,0,8,3},
        {8,3,7,6},
        {7,6,4,3},
        {4,3,1,6},
        {1,6,4,8},
        {4,8,0,7},
        {0,7,-2,4},
        {-2,4,1,1}

    },

    spark = {

        {0,7,2,2},
        {2,2,7,0},
        {7,0,2,-2},
        {2,-2,0,-7},
        {0,-7,-2,-2},
        {-2,-2,-7,0},
        {-7,0,-2,2},
        {-2,2,0,7}

    },

    chat = {

        {-7,5,7,5},
        {7,5,7,-3},
        {7,-3,-1,-3},
        {-1,-3,-5,-7},
        {-5,-7,-5,-3},
        {-5,-3,-7,-3},
        {-7,-3,-7,5},
        {-4,1,4,1}

    },

    plus = {

        {-6,0,6,0},
        {0,-6,0,6}

    },

    check = {

        {-6,0,-2,-4},
        {-2,-4,7,5}

    },

    search = {

        {-5,5,-1,6},
        {-1,6,3,4},
        {3,4,4,0},
        {4,0,2,-3},
        {2,-3,-2,-4},
        {-2,-4,-5,-2},
        {-5,-2,-6,1},
        {-6,1,-5,5},
        {2,-3,7,-7}

    },

    refresh = {

        {-6,2,-4,5},
        {-4,5,0,6},
        {0,6,4,5},
        {4,5,6,2},

        {6,2,6,7},
        {6,2,1,2},

        {6,-2,4,-5},
        {4,-5,0,-6},
        {0,-6,-4,-5},
        {-4,-5,-6,-2},

        {-6,-2,-6,-7},
        {-6,-2,-1,-2}

    },

    change = {

        {-7,3,7,3},
        {7,3,3,7},
        {7,3,3,-1},

        {7,-3,-7,-3},
        {-7,-3,-3,1},
        {-7,-3,-3,-7}

    }

}

-- ================================================================
-- BUTTON STATE RULES
-- ================================================================

local rules = {

    ["Crafter Selected"] = {
        "check",
        "normal"
    },

    -- FIX COMMISSION ICON 163

    ["Fix Commission"] = {
        "wrench",
        "normal"
    },

    ["Insert Spark"] = {
        "spark",
        "normal"
    },

    ["Contact Crafter"] = {
        "chat",
        "normal"
    },

    ["Prepare Personal Order"] = {
        "plus",
        "normal"
    },

    ["Personal Order Prepared"] = {
        "check",
        "green"
    },

    ["Track Materials"] = {
        "search",
        "normal"
    },

    ["Refresh Shopping List"] = {
        "refresh",
        "normal"
    },

    ["All Materials Collected"] = {
        "check",
        "green"
    },

    ["Select Spark to confirm price"] = {
        "spark",
        "gray"
    },

    ["Price not confirmed"] = {
        nil,
        "gray"
    },

    ["Please wait..."] = {
        nil,
        "gray"
    }

}

-- ================================================================
-- REMOVE OLD INLINE ICONS AND COLORS
-- ================================================================

local function Plain(s)

    if type(s) ~= "string" then
        return ""
    end

    return s
        :gsub("|T.-|t", "")
        :gsub("|A.-|a", "")
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :gsub("^%s+", "")
        :gsub("%s+$", "")

end

-- ================================================================
-- IDENTIFY BUTTON
-- ================================================================

local function Identify(raw)

    local s = Plain(raw)

    for label, rule in pairs(rules) do

        if s == label

            or s:sub(-#label) == label then

            return label,
                rule[1],
                rule[2]

        end

    end

    local choice = s:match(
        "Change Crafter %(%d+/%d+%)$"
    )

    if choice then

        return choice,
            "change",
            "normal"

    end

end

-- ================================================================
-- FIND ORIGINAL BUTTON LABEL
-- ================================================================

local function Label(button)

    local f =
        button.Text
        or button.label

    if f

        and f.GetText

        and f.GetFont then

        return f

    end

    for _, region in ipairs({
        button:GetRegions()
    }) do

        if region:GetObjectType() ==
            "FontString"

            and Identify(
                region:GetText()
            ) then

            return region

        end

    end

end

-- ================================================================
-- CREATE VISUAL OVERLAY
--
-- Original button remains fully functional.
-- The overlay never intercepts clicks.
-- ================================================================

local function CreateOverlay(button, source)

    local overlay = CreateFrame(

        "Frame",

        nil,

        button,

        "BackdropTemplate"

    )

    overlay:SetAllPoints(button)

    overlay:SetFrameLevel(
        button:GetFrameLevel() + 1
    )

    overlay:EnableMouse(false)

    if overlay.SetMouseClickEnabled then

        overlay:SetMouseClickEnabled(false)

    end

    if overlay.SetMouseMotionEnabled then

        overlay:SetMouseMotionEnabled(false)

    end

    overlay:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    overlay.label =
        overlay:CreateFontString(

            nil,

            "OVERLAY",

            "GameFontNormal"

        )

    local font, size, flags =
        source:GetFont()

    if font and size then

        overlay.label:SetFont(
            font,
            size,
            flags or ""
        )

    end

    overlay.label:SetShadowColor(
        0,0,0,0
    )

    overlay.label:SetShadowOffset(
        0,0
    )

    overlay.label:SetWordWrap(false)

    -- Icon container.

    overlay.glyph = CreateFrame(

        "Frame",

        nil,

        overlay

    )

    overlay.glyph:SetSize(
        16,16
    )

    overlay.glyph:EnableMouse(false)

    overlay.glyph:SetPoint(

        "RIGHT",

        overlay.label,

        "LEFT",

        -5,0

    )

    overlay.lines = {}

    overlay:Hide()

    return overlay

end

-- ================================================================
-- DRAW VECTOR ICON
-- ================================================================

local function Draw(overlay, name, color)

    local segments =
        shapes[name] or {}

    for i, segment in ipairs(segments) do

        local line =
            overlay.lines[i]

        if not line then

            line =
                overlay.glyph:CreateLine(

                    nil,

                    "ARTWORK"

                )

            -- SHARP BUTTON ICONS 142

        line:SetThickness(

            (name == "spark" or name == "search")

            and 2.4

            or 1.8

        )

            overlay.lines[i] = line

        end

        line:SetStartPoint(

            "CENTER",

            overlay.glyph,

            segment[1],

            segment[2]

        )

        line:SetEndPoint(

            "CENTER",

            overlay.glyph,

            segment[3],

            segment[4]

        )

        line:SetColorTexture(

            color[1],

            color[2],

            color[3],

            1

        )

        line:Show()

    end

    -- Hide unused line objects.

    for i = #segments + 1,
        #overlay.lines do

        overlay.lines[i]:Hide()

    end

    -- Center icon and label together.

    overlay.label:ClearAllPoints()

    overlay.label:SetPoint(

        "CENTER",

        overlay,

        "CENTER",

        #segments > 0 and 10 or 0,

        0

    )

end

-- ================================================================
-- UI ICONS FIX 144
-- ================================================================

local OriginalDraw144 = Draw

local IconTextures144 = {

    wrench = "Wrench161",

    spark = "Spark",
    chat = "Contact",
    contact = "Contact",
    plus = "Order",
    search = "Search",

    refresh = "RefreshRC3"

}

local ICON_PATH144 =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\UIIcons143\\"

local function ApplyTexture144(overlay, textureName)

    if not overlay or not overlay.glyph then
        return false
    end

    local glyph = overlay.glyph

    -- Find an object capable of creating textures.

    local parent

    if type(glyph.CreateTexture) == "function" then

        parent = glyph

    elseif type(glyph.GetParent) == "function" then

        parent = glyph:GetParent()

    end

    if not parent
        or type(parent.CreateTexture) ~= "function" then

        return false

    end

    -- Find the original icon lines.

    local lines = {}

    if type(overlay.lines) == "table" then

        for _, line in pairs(overlay.lines) do

            if line
                and type(line.Hide) == "function"
                and type(line.Show) == "function" then

                lines[#lines + 1] = line

            end

        end

    end

    if #lines == 0 then
        return false
    end

    -- Create the replacement only once.

    local icon = overlay.NewCraftIcon144

    if not icon then

        icon = parent:CreateTexture(
            nil,
            "OVERLAY",
            nil,
            5
        )

        icon:SetSize(16, 16)

        icon:SetPoint(
            "CENTER",
            glyph,
            "CENTER",
            0,
            0
        )

        icon:SetTexCoord(0, 1, 0, 1)

        icon:Hide()

        overlay.NewCraftIcon144 = icon

    end

    -- Load and validate the texture.

    if overlay.NewCraftIconName144 ~= textureName then

        local loaded = icon:SetTexture(

            ICON_PATH144 ..

            textureName ..

            ".tga"

        )

        if loaded == false
            or not icon:GetTexture() then

            icon:Hide()

            return false

        end

        overlay.NewCraftIconName144 =
            textureName

    end

    icon:SetVertexColor(1, 1, 1, 1)

    icon:SetAlpha(1)

    icon:Show()

    -- Hide the original lines only after success.

    for _, line in ipairs(lines) do

        line:Hide()

    end

    return true

end

Draw = function(overlay, name, color)

    -- Always run the complete original renderer first.

    OriginalDraw144(
        overlay,
        name,
        color
    )

    if not overlay then
        return
    end

    if overlay.NewCraftIcon144 then

        overlay.NewCraftIcon144:Hide()

    end

    local textureName =
        IconTextures144[name]

    if not textureName then
        return
    end

    -- A texture error must never interrupt button rendering.

    local ok, applied = pcall(

        ApplyTexture144,

        overlay,

        textureName

    )

    if not ok or not applied then

        if overlay.NewCraftIcon144 then

            overlay.NewCraftIcon144:Hide()

        end

        -- Restore the original icon and label.

        OriginalDraw144(
            overlay,
            name,
            color
        )

    end

end



-- ================================================================
-- UPDATE BUTTON APPEARANCE
-- ================================================================

local Update

Update = function(button)

    local data = cache[button]

    if not data then
        return
    end

    local overlay =
        data.overlay

    local text, icon, state =
        Identify(
            data.source:GetText()
        )

    if not text then

        overlay:Hide()

        data.key = nil

        return

    end

    -- Keep disabled buttons visually disabled.
    -- Completed material buttons remain green.

    if state ~= "green"

        and not button:IsEnabled() then

        state = "gray"

    end

    local hover =

        button:IsEnabled()

        and button:IsMouseOver()

    local key =

        text ..

        ":" ..

        state ..

        ":" ..

        tostring(hover)

    local level =
        button:GetFrameLevel() + 1

    if overlay:GetFrameLevel() ~=
        level then

        overlay:SetFrameLevel(level)

    end

    -- Do not repaint unchanged buttons.

    if data.key ~= key then

        local style =
            styles[state]

        local bg =

            hover

            and style.hover

            or style.bg

        overlay:SetBackdropColor(

            bg[1],

            bg[2],

            bg[3],

            1

        )

        overlay:SetBackdropBorderColor(

            style.border[1],

            style.border[2],

            style.border[3],

            1

        )

        overlay.label:SetText(text)

        overlay.label:SetTextColor(

            style.text[1],

            style.text[2],

            style.text[3],

            1

        )

        Draw(

            overlay,

            icon,

            style.icon

        )

        data.key = key

    end

    if not overlay:IsShown() then

        overlay:Show()

    end

end

-- ================================================================
-- INSTALL BUTTON APPEARANCE
-- ================================================================

local function Install(button)

    if cache[button] then

        Update(button)

        return

    end

    local source =
        Label(button)

    if not source

        or not Identify(
            source:GetText()
        ) then

        return

    end

    cache[button] = {

        source = source,

        overlay =
            CreateOverlay(
                button,
                source
            )

    }

    local function Changed()

        Update(button)

    end

    -- Preserve all original hover and click scripts.

    button:HookScript(
        "OnEnter",
        Changed
    )

    button:HookScript(
        "OnLeave",
        Changed
    )

    button:HookScript(
        "OnShow",
        Changed
    )

    -- Update immediately when the original addon
    -- changes the state of the button.

    pcall(

        hooksecurefunc,

        source,

        "SetText",

        Changed

    )

    Update(button)

end

-- ================================================================
-- FIND ACTION BUTTONS
--
-- Restrict styling to the two crafting panels.
-- Dashboard and Auction House remain unchanged.
-- ================================================================

local function Walk(frame, depth)

    if not frame

        or not frame:IsVisible() then

        return

    end

    if frame:IsObjectType("Button") then

        Install(frame)

    end

    if depth > 0 then

        for _, child in ipairs({
            frame:GetChildren()
        }) do

            Walk(
                child,
                depth - 1
            )

        end

    end

end

-- ================================================================
-- SHARED CRAFTING APPEARANCE
-- ================================================================

function P.Refresh()

    if InCombatLockdown() then
        return
    end

    -- Verified catalog recipes.

    Walk(

        _G.NewCraftOrderPlusPanel,

        3

    )

    -- Universal recipes.

    Walk(

        _G.NewCraftUniversalRecipePanel,

        3

    )

end

-- ================================================================
-- SAFE REFRESH
-- ================================================================

local function RefreshSafely()

    local ok, err = pcall(
        P.Refresh
    )

    if not ok

        and lastError ~= tostring(err) then

        lastError = tostring(err)

        print(

            "|cFFF1C40F[NewCraft+] |r" ..

            "|cFFFF6666Crafting Appearance: " ..

            lastError ..

            "|r"

        )

    elseif ok then

        lastError = nil

    end

end

-- ================================================================
-- INTEGRATE EXISTING VISUAL REFRESH
--
-- No additional ticker.
-- No modification of Universal recipe detection.
-- ================================================================

if V

    and type(V.Refresh) ==
        "function" then

    local previous =
        V.Refresh

    V.Refresh = function(...)

        previous(...)

        RefreshSafely()

    end

end

-- ================================================================
-- DIAGNOSTICS
-- ================================================================

SLASH_NEWCRAFTSTYLE1 =
    "/ncstyle"

SlashCmdList.NEWCRAFTSTYLE =
    function()

        RefreshSafely()

        local total = 0

        for button in pairs(cache) do

            if button:IsVisible() then

                total = total + 1

            end

        end

        print(

            "|cFFF1C40F[NewCraft+] |r" ..

            "Crafting style C" ..

            " | Visible styled buttons: " ..

            total

        )

    end

-- ================================================================
-- END OF CRAFTING APPEARANCE
-- ================================================================