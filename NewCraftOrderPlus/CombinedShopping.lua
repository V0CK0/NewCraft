local ADDON_NAME, NC = ...
local S, AH = NC.Shopping, NC.AuctionHouse

if not S or not AH then return end

-- ================================================================
-- NEWCRAFT+
-- PHASE 2B - COMBINED SMART SHOPPING
-- ================================================================

local view
local GOLD = "|cFFF1C40F"
local RESET = "|r"
local searchToken = 0

local WHITE =
    "Interface\\Buttons\\WHITE8X8"

local function Print(text)

    print(
        GOLD ..
        "[NewCraft+] " ..
        RESET ..
        text
    )

end

-- ================================================================
-- PURCHASE PROTECTION
-- ================================================================

local function Busy()

    local a = _G.AuctionHouseFrame

    return (
        a
        and a.BuyDialog
        and a.BuyDialog:IsShown()
    ) or (
        S.IsQueuePurchaseBusy
        and S.IsQueuePurchaseBusy()
    )

end

-- ================================================================
-- COMBINED RECIPE
-- ================================================================

local function Build(recipes)

    local r = {

        ncCombined = true,

        name =
            "All Recipes (" ..
            #recipes ..
            ")",

        recipes = recipes,

        materials = {},

        nc83 = {}

    }

    local byID = {}

    for _, recipe in ipairs(recipes) do

        for _, m in ipairs(
            recipe.materials or {}
        ) do

            local id = m.itemID

            local required =
                tonumber(m.required) or 0

            if not m.manual
                and id
                and required > 0 then

                local entry = byID[id]

                if not entry then

                    entry = {

                        itemID = id,

                        quality = m.quality,

                        required = 0,

                        name = m.name

                    }

                    byID[id] = entry

                    r.materials[
                        #r.materials + 1
                    ] = entry

                end

                entry.required =
                    entry.required + required

            end

        end

    end

    return r

end

function S.GetShoppingViewRecipe()

    return view or S.GetTrackedRecipe()

end

function S.IsCombinedShopping()

    return view ~= nil

end

-- ================================================================
-- COMBINED ORDER SUMMARY
-- ================================================================

function S.GetCombinedPrice(recipe, sync)

    local commission = 0
    local standard = 0
    local fee = 0
    local estimate = 0

    local complete = true
    local fullFee = true
    local fullEstimate = true

    local spent = 0
    local purchases = 0
    local unpriced = 0

    for _, r in ipairs(recipe.recipes) do

        local c, preview = sync(r)

        if c and r.standardPrice then

            commission =
                commission + c

            standard =
                standard + r.standardPrice

        else

            complete = false

        end

        if c or preview then

            estimate =
                estimate + (c or preview)

        else

            fullEstimate = false

        end

        if type(r.postingFee) == "number" then

            fee = fee + r.postingFee

        else

            fullFee = false

        end

        local meta = r.nc83 or {}

        spent =
            spent + (meta.spent or 0)

        purchases =
            purchases + (meta.purchases or 0)

        unpriced =
            unpriced + (meta.unpriced or 0)

    end

    recipe.commission =
        complete and commission or nil

    recipe.standardPrice =
        complete and standard or nil

    recipe.postingFee =
        fullFee and fee or nil

    recipe.nc83 = {

        spent = spent,

        purchases = purchases,

        unpriced = unpriced

    }

    recipe.ncCombinedUnknownCommission =
        not fullEstimate

    return recipe.commission,
        (fullEstimate or estimate > 0)
        and estimate or nil

end

-- ================================================================
-- ALLOCATE PURCHASE COSTS
-- ================================================================

function S.AllocateCombinedPurchase(
    recipe,
    material,
    quantity,
    quote
)

    local id = material.itemID

    local stock = math.max(
        0,
        (S.GetOwned(material) or 0)
        +
        (S.GetPending(material) or 0)
    )

    local remaining = quantity

    local parts = {}

    local last

    for _, r in ipairs(recipe.recipes) do

        local required = 0

        for _, m in ipairs(
            r.materials or {}
        ) do

            if not m.manual
                and m.itemID == id then

                required =
                    required
                    +
                    (tonumber(m.required) or 0)

            end

        end

        if required > 0 then

            last = r

            local reserved = math.min(
                stock,
                required
            )

            stock = stock - reserved

            local count = math.min(
                remaining,
                required - reserved
            )

            if count > 0 then

                parts[#parts + 1] = {

                    recipe = r,

                    count = count

                }

                remaining =
                    remaining - count

            end

        end

    end

    -- Attribute surplus to the last matching recipe.

    if remaining > 0 and last then

        local tail = parts[#parts]

        if tail and tail.recipe == last then

            tail.count =
                tail.count + remaining

        else

            parts[#parts + 1] = {

                recipe = last,

                count = remaining

            }

        end

    end

    local known =
        type(quote) == "number"
        and quote > 0

    local allocated = 0
    local cumulative = 0

    for _, part in ipairs(parts) do

        local r = part.recipe

        r.nc83 = r.nc83 or {}

        local meta = r.nc83

        meta.purchases =
            (meta.purchases or 0) + 1

        if known then

            cumulative =
                cumulative + part.count

            local cost = math.floor(
                quote * cumulative / quantity
            )

            meta.spent =
                (meta.spent or 0)
                + cost
                - allocated

            allocated = cost

        else

            meta.unpriced =
                (meta.unpriced or 0) + 1

        end

    end

end

-- ================================================================
-- SMART AUCTION SEARCH
-- ================================================================

local function SearchCurrent()

    searchToken = searchToken + 1

    local token = searchToken

    local recipe =
        S.GetShoppingViewRecipe()

    local attempts = 0

    local function Try()

        local a = _G.AuctionHouseFrame

        if token ~= searchToken
            or not a
            or not a:IsVisible()
            or Busy()
            or not recipe
            or recipe ~= S.GetShoppingViewRecipe() then

            return

        end

        local missing = false

        for _, m in ipairs(
            recipe.materials or {}
        ) do

            if (S.GetMissingToBuy(m) or 0) > 0
                and S.CanSearch(m) then

                missing = true

                break

            end

        end

        if not missing then
            return
        end

        attempts = attempts + 1

        if not AH.SearchAll(true)
            and attempts < 5 then

            C_Timer.After(0.4, Try)

        end

    end

    Try()

end

-- ================================================================
-- SWITCH SHOPPING MODE
-- ================================================================

local function Exit()

    view = nil

    searchToken = searchToken + 1

end

local function Toggle()

    if Busy() then

        Print(
            "Finish the current purchase first."
        )

        return

    end

    if view then

        Exit()

    else

        local list = S.GetRecipeQueue()

        if #list < 2 then
            return
        end

        view = Build(list)

    end

    AH.Refresh()

    SearchCurrent()

end

-- ================================================================
-- QUEUE MEMBERSHIP PROTECTION
-- ================================================================

local track = S.TrackCurrentRecipe

S.TrackCurrentRecipe = function(...)

    if Busy() then
        return track(...)
    end

    Exit()

    return track(...)

end

local remove = S.RemoveQueuedRecipe

S.RemoveQueuedRecipe = function(...)

    Exit()

    return remove(...)

end

-- ================================================================
-- SLASH COMMAND INTEGRATION
-- ================================================================

local oldSlash =
    SlashCmdList.NEWCRAFTSHOPPING

SlashCmdList.NEWCRAFTSHOPPING =
    function(message, ...)

        local cmd = (message or "")
            :lower()
            :match("^%s*(.-)%s*$")

        if view
            and cmd:match(
                "^queue select %d+$"
            ) then

            if Busy() then

                Print(
                    "Finish the current purchase first."
                )

                return

            end

            Exit()

            oldSlash(message, ...)

            AH.Refresh()

            SearchCurrent()

            return

        end

        return oldSlash(message, ...)

    end

-- ================================================================
-- COMBINED SHOPPING BUTTON
-- ================================================================

local function EnsureButton(p)

    if p.NCCombinedButton then
        return p.NCCombinedButton
    end

    local b = CreateFrame(
        "Button",
        nil,
        p,
        "BackdropTemplate"
    )

    b:SetSize(352, 30)

    b:SetBackdrop({

        bgFile = WHITE,

        edgeFile = WHITE,

        edgeSize = 1

    })

    b:SetBackdropColor(
        0.08, 0.08, 0.09, 1
    )

    b:SetBackdropBorderColor(
        0.94, 0.77, 0.06, 1
    )

    b.Text = b:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )

    b.Text:SetPoint("CENTER")

    b.Text:SetTextColor(
        0.94, 0.77, 0.06
    )

    b:SetScript(
        "OnClick",
        Toggle
    )

    b:SetScript(
        "OnDisable",
        function(self)

            self:SetAlpha(0.45)

        end
    )

    b:SetScript(
        "OnEnable",
        function(self)

            self:SetAlpha(1)

        end
    )

    p.NCCombinedButton = b

    return b

end

-- ================================================================
-- SMART SHOPPING UI
-- ================================================================

local originalRefresh = AH.Refresh

AH.Refresh = function(...)

    originalRefresh(...)

    local p = _G.NewCraftShoppingPanel

    if not p then
        return
    end

    if not p:IsVisible()
        or not S.GetTrackedRecipe() then

        if p.NCCombinedButton then

            p.NCCombinedButton:Hide()

        end

        return

    end

    -- Unified material pagination style.

    for _, button in ipairs({
        p.Previous,
        p.Next
    }) do

        button:SetBackdropColor(
            0.08, 0.08, 0.09, 1
        )

        button:SetBackdropBorderColor(
            0.94, 0.77, 0.06, 1
        )

        if button.Text then

            button.Text:SetTextColor(
                0.94, 0.77, 0.06, 1
            )

        end

    end

    -- Remove button is only visible in single recipe mode.

    p.Clear:SetShown(not view)

    local count = #S.GetRecipeQueue()

    if count < 2 then

        p.Clear:SetEnabled(true)

        if p.NCCombinedButton then

            p.NCCombinedButton:Hide()

        end

        return

    end

    local b = EnsureButton(p)

    local point, rel, rp, x, y =
        p.Clear:GetPoint(1)

    if not point then
        return
    end

    b:ClearAllPoints()

    b:SetPoint(
        point, rel, rp, x, y
    )

    b:SetWidth(
        p.Clear:GetWidth()
    )

    b.Text:SetText(

        view

        and "Back to Selected Recipe"

        or (
            "Shop All Recipes ("
            .. count
            .. ")"
        )

    )

    b:SetEnabled(not Busy())

    b:Show()

    p.Clear:ClearAllPoints()

    p.Clear:SetPoint(
        point,
        rel,
        rp,
        x,
        y - 37
    )

    p:SetHeight(
        p:GetHeight() + (view and 3 or 37)
    )

    p.Clear:SetEnabled(not view)

    -- COMBINED MODE

    if view then

        -- Header icon is managed by RecipeQueue.

        p.RecipeName:SetText(
            GOLD ..
            view.name ..
            RESET
        )

        if p.NCQueue2 then

            local n = p.NCQueue2

            n.label:SetText(
                GOLD ..
                "COMBINED SHOPPING" ..
                RESET
            )

            n.prev:Hide()

            n.next:Hide()

        end

        if p.SearchAll:IsEnabled() then

            p.SearchAll.Text:SetText(
                "Shop All Missing Materials"
            )

        end

        p.EstimateNote:SetText(
            "Check special reagents in each order."
        )

    elseif p.NCQueue2 then

        p.NCQueue2.prev:Show()

        p.NCQueue2.next:Show()

    end

end

-- ================================================================
-- AUCTION HOUSE CLOSED
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent(
    "AUCTION_HOUSE_CLOSED"
)

events:SetScript("OnEvent", function()

    if not view then
        return
    end

    local closingView = view

    local function Finish()

        if view ~= closingView then
            return
        end

        local a = _G.AuctionHouseFrame

        if a and a:IsVisible() then
            return
        end

        if S.IsQueuePurchaseBusy
            and S.IsQueuePurchaseBusy() then

            C_Timer.After(
                0.5,
                Finish
            )

        else

            Exit()

        end

    end

    C_Timer.After(
        0.5,
        Finish
    )

end)