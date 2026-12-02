local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- DEFAULT WINDOW LAYOUT v0.9.2
-- ================================================================

local GAP = 4

local states = {}

local names = {

    "NewCraftOrderPlusPanel",

    "NewCraftOrderHistory91Panel",

    "NewCraftOrderHistoryPanel"

}

-- ================================================================
-- CHECK SAVED WINDOW POSITION
--
-- Custom user positions always take priority.
-- ================================================================

local function HasSavedPosition(name)

    local db = NewCraftOrderPlusDB

    local layout =
        db and db.dashboard92

    local positions =
        layout and layout.positions

    return positions
        and type(positions[name]) == "table"

end

-- ================================================================
-- WATCH WINDOW MOVEMENT
--
-- Do not change anchors while the user is dragging.
-- ================================================================

local function Watch(name, f)

    local state = states[name]

    if state and state.frame == f then
        return state
    end

    state = {

        frame = f,

        moving = false

    }

    states[name] = state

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

            state.moving = false

        end

    )

    return state

end

-- ================================================================
-- SAFE WINDOW ANCHOR
--
-- Only update when the position actually changes.
-- ================================================================

local function Anchor(
    f,
    point,
    relative,
    relativePoint,
    x,
    y
)

    local a, b, c, ox, oy =
        f:GetPoint(1)

    if f:GetNumPoints() == 1

        and a == point

        and b == relative

        and c == relativePoint

        and math.abs((ox or 0) - x) < 0.1

        and math.abs((oy or 0) - y) < 0.1 then

        return

    end

    f:ClearAllPoints()

    f:SetPoint(

        point,

        relative,

        relativePoint,

        x,

        y

    )

end

-- ================================================================
-- SCREEN SPACE CHECK
--
-- Supports different resolutions and UI scales.
-- ================================================================

local function CanDock(f, relative)

    local rs =
        relative:GetEffectiveScale()

    local fs =
        f:GetEffectiveScale()

    local us =
        UIParent:GetEffectiveScale()

    local right =
        relative:GetRight()

    local top =
        relative:GetTop()

    local screenRight =
        UIParent:GetRight()

    local screenBottom =
        UIParent:GetBottom()

    if not right

        or not top

        or not screenRight

        or not screenBottom

        or rs <= 0

        or fs <= 0

        or us <= 0 then

        return false

    end

    return

        right * rs

        + GAP * us

        + f:GetWidth() * fs

        <= screenRight * us

        and

        top * rs

        - f:GetHeight() * fs

        >= screenBottom * us

end

-- ================================================================
-- DOCK WINDOW TO THE RIGHT
-- ================================================================

local function Dock(f, relative)

    local offset =

        GAP *

        UIParent:GetEffectiveScale() /

        f:GetEffectiveScale()

    Anchor(

        f,

        "TOPLEFT",

        relative,

        "TOPRIGHT",

        offset,

        0

    )

end

-- ================================================================
-- APPLY DEFAULT WINDOW LAYOUT
-- ================================================================

local function Apply()

    -- Avoid repositioning windows during combat.

    if InCombatLockdown
        and InCombatLockdown() then

        return

    end

    -- Discover existing NewCraft windows.

    for _, name in ipairs(names) do

        local f = _G[name]

        if f then

            Watch(name, f)

        end

    end

    -- ============================================================
    -- BLIZZARD CRAFTING ORDERS
    -- ============================================================

    local root =
        _G.ProfessionsCustomerOrdersFrame

    local main =
        _G.NewCraftOrderPlusPanel

    local crafting =

        root

        and root:IsVisible()

        and main

        and main:IsVisible()

    -- ============================================================
    -- MAIN NEWCRAFT+ PANEL
    --
    -- Align with the top-right corner of Crafting Orders.
    -- ============================================================

    if crafting

        and not HasSavedPosition(names[1])

        and not states[names[1]].moving then

        if CanDock(main, root) then

            Dock(main, root)

        else

            -- Original position for smaller screens.

            Anchor(

                main,

                "TOPLEFT",

                main:GetParent(),

                "TOPRIGHT",

                12,

                0

            )

        end

    end

    -- ============================================================
    -- ORDER HISTORY
    --
    -- Dock to the right of NewCraft+.
    -- Center the history when Crafting Orders is closed.
    -- ============================================================

    for i = 2, #names do

        local name = names[i]

        local f = _G[name]

        if f

            and f:IsVisible()

            and not HasSavedPosition(name)

            and not states[name].moving then

            if crafting

                and not states[names[1]].moving

                and CanDock(f, main) then

                Dock(f, main)

            elseif not crafting

                or not states[names[1]].moving then

                Anchor(

                    f,

                    "CENTER",

                    UIParent,

                    "CENTER",

                    0,

                    0

                )

            end

        end

    end

end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local event =
    CreateFrame("Frame")

event:RegisterEvent(
    "PLAYER_LOGIN"
)

event:SetScript(

    "OnEvent",

    function(self)

        self:UnregisterEvent(
            "PLAYER_LOGIN"
        )

        C_Timer.After(

            0.6,

            Apply

        )

        -- Local window layout checks only.
        -- No server requests or chat spam.

        C_Timer.NewTicker(

            0.5,

            Apply

        )

    end

)