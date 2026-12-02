local ADDON_NAME, NC = ...

-- ================================================================
-- CRAFTING PANEL POLISH 161
-- NewCraft+
--
-- Presentation only.
-- No order submission, price changes or database writes.
-- ================================================================

local P = {}

NC.CraftingPanelPolish = P

local GOLD = "|cFFFFD700"
local WHITE = "|cFFFFFFFF"
local GRAY = "|cFFAAAAAA"
local R = "|r"

local MEDIA =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\"

local ICONS =
    MEDIA .. "UIIcons143\\"

local VERSION = NC.Config.Version

local queued = false
local lastError

local visualHooked = false
local universalHooked = false
local shoppingHooked = false

local results = {

    tip = false,

    commissionIcon = false,

    customCraft = false,

    shopping = false

}

-- ================================================================
-- SAFE HELPERS
-- ================================================================

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, value = pcall(fn, ...)

    if not ok then
        return nil
    end

    if issecretvalue
        and issecretvalue(value) then

        return nil

    end

    return value

end

local function Number(value)

    if issecretvalue
        and issecretvalue(value) then

        return nil

    end

    if type(value) ~= "number"
        or value ~= value
        or value < 0
        or value == math.huge then

        return nil

    end

    return value

end

local function Raw(region)

    local value = Safe(
        region.GetText,
        region
    )

    if type(value) ~= "string" then
        return ""
    end

    return value

end

local function Plain(value)

    return (value or "")
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :gsub("|T.-|t", "")
        :gsub("|A.-|a", "")
        :match("^%s*(.-)%s*$")

end

local function SetText(region, value)

    if region
        and Raw(region) ~= value then

        region:SetText(value)

    end

end

local function Money(value)

    value = math.floor(
        Number(value) or 0
    )

    local gold =
        math.floor(value / 10000)

    local silver =
        math.floor(value / 100) % 100

    local copper =
        value % 100

    local formatted =
        tostring(gold)

    while true do

        local count

        formatted, count =
            formatted:gsub(
                "^(%d+)(%d%d%d)",
                "%1,%2"
            )

        if count == 0 then
            break
        end

    end

    local text =
        formatted .. " G"

    if silver > 0 then

        text =
            text .. " " .. silver .. " S"

    end

    if copper > 0 then

        text =
            text .. " " .. copper .. " C"

    end

    return text

end

-- ================================================================
-- COLLECT VISIBLE TEXT REGIONS
-- Only within known NewCraft windows.
-- ================================================================

local function Collect(frame, list, depth)

    if not frame
        or depth > 7
        or not frame:IsVisible() then

        return

    end

    if frame.GetRegions then

        for _, region in ipairs({
            frame:GetRegions()
        }) do

            if region.GetObjectType
                and region:GetObjectType() == "FontString"
                and region:IsVisible()
                and region:GetAlpha() > 0 then

                list[#list + 1] = region

            end

        end

    end

    if frame.GetChildren then

        for _, child in ipairs({
            frame:GetChildren()
        }) do

            Collect(
                child,
                list,
                depth + 1
            )

        end

    end

end

local function TextRegions(frame)

    local list = {}

    Collect(
        frame,
        list,
        0
    )

    return list

end

local function FindExact(list, wanted)

    for _, region in ipairs(list) do

        if Plain(Raw(region)) == wanted then
            return region
        end

    end

end

local function FindPrefix(list, wanted)

    for _, region in ipairs(list) do

        local value =
            Plain(Raw(region))

        if value:sub(1, #wanted) == wanted then
            return region
        end

    end

end

-- ================================================================
-- GET VERIFIED COMMISSION STATE
-- ================================================================

local function CommissionState()

    local S = NC.Shopping

    if not S then
        return nil
    end

    local form = Safe(
        S.GetCurrentForm
    )

    if not form
        or not form.order
        or form.pendingOrderPlacement then

        return nil

    end

    local recipeID =
        Number(form.order.spellID)

    if not recipeID then
        return nil
    end

    local ok, entry, isTest = pcall(
        NC.GetCatalogEntry,
        recipeID
    )

    if not ok
        or not entry
        or isTest then

        return nil

    end

    local price = Safe(
        NC.GetRecipePriceState,
        form,
        entry
    )

    if type(price) ~= "table"
        or price.verified ~= true
        or Number(price.commission) == nil then

        return nil

    end

    local state = Safe(
        NC.GetCommissionProtectionState,
        form,
        price.commission
    )

    if type(state) ~= "table" then
        return nil
    end

    return state

end

-- ================================================================
-- VOLUNTARY TIP DISPLAY
-- ================================================================

-- ================================================================
-- POLISH HOTFIX 162
-- Synchronous label rendering.
-- ================================================================

local TextGuards162 =
    setmetatable({}, { __mode = "k" })

local function Normalize162(value)

    if type(value) ~= "string" then
        return nil
    end

    return value
        :lower()
        :gsub("%s+", "")
        :gsub("'", "")

end

local function TipState162()

    local state =
        CommissionState()

    if not state
        or state.status ~= "EXTRA" then

        return nil

    end

    local actual =
        Number(state.actual)

    local extra =
        Number(state.difference)

    if not actual
        or not extra
        or extra <= 0 then

        return nil

    end

    local S = NC.Shopping

    local form =
        S and Safe(S.GetCurrentForm)

    if not form
        or not form.order
        or not form.OrderRecipientTarget then

        return nil

    end

    if form.order.orderType ~=
        Enum.CraftingOrderType.Personal then

        return nil

    end

    local recipeID =
        Number(form.order.spellID)

    if not recipeID then
        return nil
    end

    local entry =
        Safe(
            NC.GetCatalogEntry,
            recipeID
        )

    if not entry or not entry.crafter then
        return nil
    end

    local recipient = Safe(

        form.OrderRecipientTarget.GetText,

        form.OrderRecipientTarget

    )

    local expected =
        Normalize162(entry.crafter)

    local selected =
        Normalize162(recipient)

    if not expected
        or expected ~= selected then

        return nil

    end

    return actual, extra

end

local function TipText162(extra)

    return

        GOLD ..

        "|T" .. MEDIA ..

        "TipHeart.tga:12:12:0:0|t " ..

        "+" ..

        Money(extra) ..

        " tip" ..

        R

end

local function TotalText162(actual)

    return

        WHITE ..

        "Total " ..

        Money(actual) ..

        R

end

-- Transform only the already identified addon labels.
-- Execute immediately when the original renderer writes text.

local function GuardText162(region, kind)

    if not region
        or TextGuards162[region] then

        return

    end

    local guard = {

        busy = false,

        kind = kind

    }

    local ok = pcall(

        hooksecurefunc,

        region,

        "SetText",

        function(self, value)

            if guard.busy
                or type(value) ~= "string"
                or InCombatLockdown() then

                return

            end

            if issecretvalue
                and issecretvalue(value) then

                return

            end

            local plain =
                Plain(value)

            if guard.kind == "tip" then

                if not plain:match("^Tip%s*%+")
                    and not plain:match("^Optional tip:") then

                    return

                end

            elseif guard.kind == "total" then

                if not plain:match("^Save%s+") then

                    return

                end

            else

                return

            end

            local actual, extra =
                TipState162()

            if not actual then
                return
            end

            local replacement

            if guard.kind == "tip" then

                replacement =
                    TipText162(extra)

            else

                replacement =
                    TotalText162(actual)

            end

            if Raw(self) == replacement then
                return
            end

            guard.busy = true

            pcall(

                self.SetText,

                self,

                replacement

            )

            guard.busy = false

        end

    )

    if ok then

        TextGuards162[region] =
            guard

    end

end

local function PolishTip(regions)

    local tipLabel
    local totalLabel

    for _, region in ipairs(regions) do

        local text =
            Plain(Raw(region))

        if text:match("^Tip%s*%+")

            or text:match("^Optional tip:")

            or text:match("^%+.+ tip$") then

            tipLabel = region

        elseif text:match("^Save%s+")

            or (

                TextGuards162[region]

                and TextGuards162[region].kind == "total"

            ) then

            totalLabel = region

        end

    end

    if not tipLabel
        or not totalLabel then

        return false

    end

    local actual, extra =
        TipState162()

    if not actual then
        return false
    end

    GuardText162(
        tipLabel,
        "tip"
    )

    GuardText162(
        totalLabel,
        "total"
    )

    SetText(

        tipLabel,

        TipText162(extra)

    )

    SetText(

        totalLabel,

        TotalText162(actual)

    )

    return true

end

-- ================================================================
-- FIND EXISTING BUTTON
-- ================================================================

local function FindButton(region, boundary)

    local parent =
        region:GetParent()

    for i = 1, 8 do

        if not parent
            or parent == boundary then

            return nil

        end

        if parent.GetObjectType
            and parent:GetObjectType() == "Button" then

            return parent

        end

        parent =
            parent:GetParent()

    end

end

-- ================================================================
-- REUSE EXISTING ICON RENDERER
-- ================================================================

local function ReplaceGlyph(
    region, boundary, filename
)

    local parent =
        region:GetParent()

    for i = 1, 8 do

        if not parent
            or parent == boundary then

            break

        end

        local icon =
            parent.NewCraftIcon144

        if icon
            and icon:IsShown() then

            local loaded = icon:SetTexture(
                ICONS .. filename
            )

            if loaded ~= false
                and icon:GetTexture() then

                icon:SetVertexColor(
                    1, 1, 1, 1
                )

                -- Let the existing renderer restore its
                -- normal icon on the next state update.

                parent.NewCraftIconName144 =
                    nil

                return true

            end

        end

        parent =
            parent:GetParent()

    end

    return false

end

-- ================================================================
-- FIX COMMISSION ICON
-- ================================================================

local function PolishFixButton(panel, regions)

    for _, region in ipairs(regions) do

        if Plain(Raw(region)) == "Fix Commission" then

            local overlay = region:GetParent()

            if overlay
                and overlay.NewCraftIconName144 == "Wrench161"
                and overlay.NewCraftIcon144
                and overlay.NewCraftIcon144:IsVisible() then

                return true

            end

        end

    end

    return false

end

-- ================================================================
-- UNVERIFIED CUSTOM CRAFT
-- Crafter Selected does not imply a confirmed price.
-- ================================================================

local function PolishCustomCraft(
    panel, regions
)

    local custom = FindExact(
        regions,
        "CUSTOM CRAFT"
    )

    local unconfirmed = FindExact(
        regions,
        "PRICE NOT CONFIRMED"
    )

    if not custom
        or not unconfirmed then

        return false

    end

    local region =

        FindExact(

            regions,

            "Personal Order Prepared"

        )

        or FindExact(

            regions,

            "Crafter Selected"

        )

    if not region then
        return false
    end

    local button =
        FindButton(region, panel)

    if not button
        or not button.GetBackdrop
        or not button:GetBackdrop() then

        return false

    end

    local raw =
        Raw(region)

    if raw:find("|T", 1, true)
        or raw:find("|A", 1, true) then

        SetText(

            region,

            "|T" ..

            ICONS ..

            "Check161.tga:16:16:0:0|t " ..

            GOLD ..

            "Crafter Selected" ..

            R

        )

    else

        SetText(

            region,

            GOLD ..

            "Crafter Selected" ..

            R

        )

        ReplaceGlyph(

            region,

            panel,

            "Check161.tga"

        )

    end

    button:SetBackdropColor(
        0.13, 0.11, 0.04, 1
    )

    button:SetBackdropBorderColor(
        1, 0.84, 0, 1
    )

    return true

end

-- ================================================================
-- SMART SHOPPING BRANDING
-- ================================================================

local function PolishShopping()

    local panel =
        _G.NewCraftShoppingPanel

    if not panel
        or not panel:IsVisible() then

        return false

    end

    local regions =
        TextRegions(panel)

    for _, region in ipairs(regions) do

        local raw =
            Raw(region)

        local plain =
            Plain(raw)

        if plain == "NewCraft Smart Shopping" then

            SetText(

                region,

                raw:gsub(

                    "NewCraft Smart Shopping",

                    "NewCraft+ Smart Shopping"

                )

            )

        elseif plain == "Order+ savings" then

            SetText(

                region,

                raw:gsub(

                    "Order%+ savings",

                    "NewCraft+ savings"

                )

            )

        elseif plain:match(
            "^NewCraft%+ v%d"
        ) or plain:match(
            "^NewCraft Order%+ v%d"
        ) then

            SetText(

                region,

                GRAY ..

                "NewCraft+ v" ..

                VERSION ..

                R

            )

        end

    end

    return true

end

-- ================================================================
-- APPLY PRESENTATION CHANGES
-- ================================================================

local function Run()

    if InCombatLockdown() then
        return
    end

    results.tip = false

    results.commissionIcon = false

    results.customCraft = false

    results.shopping = false

    local panels = {

        "NewCraftOrderPlusPanel",

        "NewCraftUniversalRecipePanel"

    }

    for _, name in ipairs(panels) do

        local panel =
            _G[name]

        if panel
            and panel:IsVisible() then

            local regions =
                TextRegions(panel)

            if PolishTip(regions) then
                results.tip = true
            end

            if PolishFixButton(
                panel,
                regions
            ) then

                results.commissionIcon = true

            end

            if PolishCustomCraft(
                panel,
                regions
            ) then

                results.customCraft = true

            end

        end

    end

    results.shopping =
        PolishShopping()

end

function P.Refresh()

    local ok, err =
        pcall(Run)

    if not ok then

        err = tostring(err)

        if err ~= lastError then

            lastError = err

            print(

                GOLD ..

                "[NewCraft+] " ..

                R ..

                "Panel Polish: " ..

                err

            )

        end

    else

        lastError = nil

    end

end

-- ================================================================
-- REUSE EXISTING REFRESH CYCLE
-- No new repeating ticker.
-- ================================================================

local function QueueRefresh()

    -- Run in the original refresh cycle.
    -- No delayed visual rewrite.

    if queued then
        return
    end

    queued = true

    local ok, err = pcall(
        P.Refresh
    )

    queued = false

    if not ok then

        local message =
            tostring(err)

        if message ~= lastError then

            lastError = message

            print(

                GOLD ..

                "[NewCraft+] " ..

                R ..

                "Polish refresh: " ..

                message

            )

        end

    end

end

local function InstallHooks()

    local V =
        NC.VisualIdentity

    local U =
        NC.UniversalRecipes

    local AH =
        NC.AuctionHouse

    if not visualHooked
        and V
        and type(V.Refresh) == "function" then

        hooksecurefunc(

            V,

            "Refresh",

            QueueRefresh

        )

        visualHooked = true

    end

    if not universalHooked
        and U
        and type(U.Refresh) == "function" then

        hooksecurefunc(

            U,

            "Refresh",

            QueueRefresh

        )

        universalHooked = true

    end

    if not shoppingHooked
        and AH
        and type(AH.Refresh) == "function" then

        hooksecurefunc(

            AH,

            "Refresh",

            QueueRefresh

        )

        shoppingHooked = true

    end

end

-- ================================================================
-- MANUAL DIAGNOSTICS
-- ================================================================

SLASH_NEWCRAFTPOLISH1611 =
    "/ncpolish"

SlashCmdList.NEWCRAFTPOLISH161 =
    function()

        InstallHooks()

        P.Refresh()

        print(
            GOLD .. "NewCraft+ Panel Polish" .. R
        )

        print(
            "Version: " .. VERSION
        )

        print(
            "Visual hook: " .. tostring(visualHooked)
        )

        print(
            "Universal hook: " .. tostring(universalHooked)
        )

        print(
            "Shopping hook: " .. tostring(shoppingHooked)
        )

        print(
            "Tip display: " .. tostring(results.tip)
        )

        print(
            "Fix icon: " .. tostring(results.commissionIcon)
        )

        print(
            "Custom craft: " .. tostring(results.customCraft)
        )

        print(
            "Shopping visible: " .. tostring(results.shopping)
        )

    end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local events =
    CreateFrame("Frame")

events:RegisterEvent(
    "PLAYER_LOGIN"
)

events:SetScript(

    "OnEvent",

    function(self)

        self:UnregisterEvent(
            "PLAYER_LOGIN"
        )

        InstallHooks()

        C_Timer.After(

            3,

            function()

                InstallHooks()

                QueueRefresh()

            end

        )

    end

)

InstallHooks()