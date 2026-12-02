
local ADDON_NAME, NC = ...
local S, AH = NC.Shopping, NC.AuctionHouse

if not S or not AH then return end

local VERSION = NC.Config.Version

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local ORANGE = "|cFFFFB74D"
local GRAY = "|cFF999999"
local RESET = "|r"

local prices = {}
local pending

function S.IsQueuePurchaseBusy()
    return pending ~= nil
end
local nextSearch
local installed = false

-- ================================================================
-- HELPERS
-- ================================================================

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

local function Number(n)
    if issecretvalue and issecretvalue(n) then
        return nil
    end

    if type(n) == "number"
        and n >= 0
        and n < math.huge then

        return n
    end
end

local function Print(text)
    print(
        GOLD ..
        "[NewCraft+] " ..
        RESET ..
        tostring(text)
    )
end

local function Format(value)
    return S.FormatMoney(value)
end

local function Settings()
    if type(NewCraftOrderPlusDB) ~= "table" then
        NewCraftOrderPlusDB = {}
    end

    if type(NewCraftOrderPlusDB.shopping83) ~= "table" then
        NewCraftOrderPlusDB.shopping83 = {}
    end

    return NewCraftOrderPlusDB.shopping83
end

local function Debug(text)
    if NC.IsDeveloperMode and NC.IsDeveloperMode() then

        Print(
            GRAY ..
            "[Shopping Debug] " ..
            tostring(text) ..
            RESET
        )
    end
end

local function Meta(recipe)
    if type(recipe.nc83) ~= "table" then

        recipe.nc83 = {
            spent = 0,
            purchases = 0,
            unpriced = 0
        }
    end

    return recipe.nc83
end

local function Discount(gold)
    return math.floor(
        gold *
        10000 *
        (100 - NC.Config.Discount) / 100
    )
end

-- ================================================================
-- COMMISSION SYNCHRONIZATION
-- ================================================================

local function SyncPrice(recipe)

    if recipe.ncCombined then

        return S.GetCombinedPrice(
            recipe,
            SyncPrice
        )

    end
    local meta = Meta(recipe)

    local entry =
        NC.GetCatalogEntry(recipe.recipeID)

    local form = S.GetCurrentForm()

    local standard
    local preview

    local matches =
        form and S.MatchesForm(recipe, form)

    if not entry then

        meta.level = nil

    elseif type(entry.prices) == "table"
        and not entry.pvp then

        if matches
            and not form.pendingOrderPlacement then

            local state = Safe(
                NC.GetRecipePriceState,
                form,
                entry
            )

            meta.level =
                state
                and state.verified
                and state.level
                or nil
        end

        standard = Number(
            entry.prices[meta.level or -1]
        )

        for _, value in pairs(entry.prices) do

            value = Number(value)

            if value and value > 0 then

                preview = math.min(
                    preview or value,
                    value
                )
            end
        end

    else

        standard = Number(
            NC.GetStandardPrice(
                entry,
                recipe.isRecraft == true
            )
        )
    end

    if matches
        and not form.pendingOrderPlacement then

        recipe.postingFee =
            Number(form.depositCost)
    end

    recipe.commission =
        standard
        and Discount(standard)
        or nil

    recipe.standardPrice =
        standard
        and standard * 10000
        or nil

    return recipe.commission,
        preview and Discount(preview) or nil
end

-- ================================================================
-- TRACKED RECIPE
-- ================================================================

local originalTrack = S.TrackCurrentRecipe

S.TrackCurrentRecipe = function(...)

    local before = S.GetTrackedRecipe()
    local form = S.GetCurrentForm()

    local same =
        before
        and form
        and S.MatchesForm(before, form)

    local previousMeta =
        same and Meta(before)

    originalTrack(...)

    local after = S.GetTrackedRecipe()

    if after and after ~= before then

        if previousMeta then
            after.nc83 = previousMeta
        end

        pending = nil
        nextSearch = nil

        SyncPrice(after)
    end
end

local function AuctionVisible()
    local auction = _G.AuctionHouseFrame

    if auction and auction:IsVisible() then
        return auction
    end
end

local function FindMaterial(recipe, itemID)
    if not recipe or not itemID then
        return nil
    end

    for _, material in ipairs(
        recipe.materials or {}
    ) do

        if not material.manual
            and material.itemID == itemID then

            return material
        end
    end
end

-- ================================================================
-- MARKET PRICE CACHE
-- ================================================================

local function ReadPrices()
    local results = Safe(
        C_AuctionHouse.GetBrowseResults
    )

    if type(results) ~= "table" then
        return
    end

    for _, row in ipairs(results) do

        local id =
            row.itemKey
            and row.itemKey.itemID

        local unit = Number(row.minPrice)
        local quantity = Number(row.totalQuantity)

        if id
            and unit
            and unit > 0
            and quantity then

            prices[id] = {
                unit = unit,
                quantity = quantity,
                time = GetTime()
            }
        end
    end
end

local function MaterialCost(recipe)
    local total = 0
    local unknown = 0

    for _, material in ipairs(
        recipe.materials or {}
    ) do

        local missing =
            S.GetMissingToBuy(material)

        if missing ~= 0 then

            local price = prices[material.itemID]

            if missing
                and missing > 0
                and S.CanSearch(material)
                and price
                and GetTime() - price.time <= 180
                and price.quantity >= missing then

                total = total + math.floor(
                    price.unit * missing
                )

            else

                unknown = unknown + 1
            end
        end
    end

    return total, unknown
end

-- ================================================================
-- ORDER SUMMARY
-- ================================================================

-- NC_SHOPPING_SUMMARY_RC3

local function Decorate(panel, recipe)

    local summary = panel.Summary

    if not summary then
        return
    end

    local meta = Meta(recipe)

    local spent =
        Number(meta.spent) or 0

    local purchased =
        Number(meta.purchases) or 0

    local unpriced =
        Number(meta.unpriced) or 0

    local materials, unknown =
        MaterialCost(recipe)

    local partial =
        unknown > 0 or unpriced > 0

    -- Materials only.
    -- Do not include commission or posting fees.

    local total =
        materials + spent



    summary.Materials:SetText(

        unknown > 0

        and ORANGE ..
            Format(materials) ..
            " + ?" ..
            RESET

        or Format(materials)

    )

    summary.Purchased:SetText(

        (purchased > 0 or spent > 0 or unpriced > 0)

        and (

            (unpriced > 0 and ORANGE or GREEN) ..

            Format(spent) ..

            (unpriced > 0 and " + ?" or "") ..

            RESET

        )

        or GRAY .. "None recorded" .. RESET

    )

    summary.Total:SetText(

        partial

        and ORANGE ..
            Format(total) ..
            " + ?" ..
            RESET

        or GOLD ..
            "~ " ..
            Format(total) ..
            RESET

    )

    panel.EstimateNote:SetText(

        GRAY ..

        "Market estimates + recorded purchase quotes." ..

        RESET

    )

    panel.EstimateNote:SetWordWrap(false)

    if panel.CompleteText:IsShown() then

        panel.CompleteText:SetText(

            GREEN ..

            "SHOPPING COMPLETE - Return to Crafting Orders." ..

            RESET

        )

    end

end

local originalRefresh = AH.Refresh

AH.Refresh = function(...)

    local recipe = (S.GetShoppingViewRecipe or S.GetTrackedRecipe)()

    local commission
    local preview

    if recipe then
        commission, preview = SyncPrice(recipe)
    end

    originalRefresh(...)

    local panel = _G.NewCraftShoppingPanel

    if recipe
        and panel
        and panel:IsVisible() then

        Decorate(
            panel,
            recipe,
            commission,
            preview
        )
    end
end

-- ================================================================
-- SMART SEARCH NEXT
-- ================================================================

local function SearchNext(recipe)
    local auction = AuctionVisible()

    if not auction then
        return false
    end

    if auction.BuyDialog
        and auction.BuyDialog:IsShown() then

        return false
    end

    if not C_AuctionHouse.MakeItemKey
        or not C_AuctionHouse.SearchForItemKeys then

        return false
    end

    if C_AuctionHouse.IsThrottledMessageSystemReady
        and not Safe(
            C_AuctionHouse.IsThrottledMessageSystemReady
        ) then

        return false
    end

    for _, material in ipairs(
        recipe.materials or {}
    ) do

        local missing =
            S.GetMissingToBuy(material)

        if missing
            and missing > 0
            and S.CanSearch(material) then

            local key = Safe(
                C_AuctionHouse.MakeItemKey,
                material.itemID
            )

            if not key then
                return false
            end

            local sorts = {}

            if Enum.AuctionHouseSortOrder
                and Enum.AuctionHouseSortOrder.Price then

                sorts[1] = {
                    sortOrder =
                        Enum.AuctionHouseSortOrder.Price,

                    reverseSort = false
                }
            end

            local ok = pcall(function()

                if auction.SetDisplayMode
                    and AuctionHouseFrameDisplayMode then

                    auction:SetDisplayMode(
                        AuctionHouseFrameDisplayMode.Buy
                    )
                end

                if auction.GetCategoriesList then

                    local categories =
                        auction:GetCategoriesList()

                    if categories
                        and categories.SetSelectedCategory then

                        categories:SetSelectedCategory(nil)
                    end
                end

                auction.isDisplayingFavorites = false

                C_AuctionHouse.SearchForItemKeys(
                    {key},
                    sorts
                )

                if auction.TriggerEvent
                    and AuctionHouseFrameMixin
                    and AuctionHouseFrameMixin.Event
                    and AuctionHouseFrameMixin.Event.BrowseSearchStarted then

                    auction:TriggerEvent(
                        AuctionHouseFrameMixin.Event.BrowseSearchStarted
                    )
                end

                if auction.BrowseResultsFrame
                    and auction.BrowseResultsFrame.UpdateHeaders then

                    auction.BrowseResultsFrame:UpdateHeaders()
                end
            end)

            if ok then

                Debug(
                    "Searching next material: " ..
                    tostring(
                        material.name
                        or material.itemID
                    )
                )
            end

            return ok
        end
    end

    return true
end

local function TryNext()
    local request = nextSearch

    if not request then
        return
    end

    local auction = AuctionVisible()

    if not auction
        or (S.GetShoppingViewRecipe or S.GetTrackedRecipe)() ~= request.recipe
        or Settings().autoNext == false
        or GetTime() > request.expires then

        nextSearch = nil

        return
    end

    if GetTime() < request.earliest then
        return
    end

    if auction.BuyDialog
        and auction.BuyDialog:IsShown() then

        return
    end

    if auction.GetDisplayMode
        and AuctionHouseFrameDisplayMode then

        local mode = Safe(
            auction.GetDisplayMode,
            auction
        )

        local modes =
            AuctionHouseFrameDisplayMode

        if mode
            and mode ~= modes.Buy
            and mode ~= modes.CommoditiesBuy then

            nextSearch = nil

            return
        end
    end

    local frame =
        auction.CommoditiesBuyFrame

    if frame and frame:IsVisible() then

        local current = Safe(
            frame.GetItemID,
            frame
        )

        if current and current ~= request.id then

            nextSearch = nil

            return
        end
    end

    if S.GetMissingToBuy(request.material) ~= 0 then
        return
    end

    if SearchNext(request.recipe) then
        nextSearch = nil
    end
end

-- ================================================================
-- PURCHASE TRANSACTION
-- ================================================================

local function StartPurchase(itemID, quantity)
    S.HideShoppingPriceWarning()

    pending = nil
    nextSearch = nil

    local recipe = (S.GetShoppingViewRecipe or S.GetTrackedRecipe)()

    local material =
        FindMaterial(recipe, itemID)

    quantity = Number(quantity)

    if not AuctionVisible()
        or not material
        or not quantity
        or quantity <= 0 then

        return
    end

    pending = {
        recipe = recipe,
        material = material,
        id = itemID,
        quantity = quantity,

        name = Safe(
            C_Item and C_Item.GetItemNameByID,
            itemID
        ),

        time = GetTime(),
        confirmed = false,
        quote = nil
    }

    Debug(
        "Purchase started: " ..
        tostring(material.name or itemID) ..
        " x" ..
        quantity
    )
end

local function ConfirmPurchase(itemID, quantity)
    if not pending then
        return
    end

    if pending.id ~= itemID
        or pending.quantity ~= quantity then

        pending = nil

        return
    end

    pending.confirmed = true
    pending.time = GetTime()

    Debug(
        "Purchase confirmed: " ..
        tostring(itemID) ..
        " x" ..
        tostring(quantity)
    )
end

-- ================================================================
-- CONFIRMED PURCHASE SUCCESS
-- ================================================================

local function RecordPurchase(
    event,
    itemID,
    quantity
)
    local request = pending

    if not request
        or not request.confirmed then

        return
    end

    if GetTime() - request.time > 30 then

        pending = nil

        return
    end

    if (S.GetShoppingViewRecipe or S.GetTrackedRecipe)() ~= request.recipe then

        pending = nil

        return
    end

    if itemID and itemID ~= request.id then
        return
    end

    if quantity and quantity ~= request.quantity then
        return
    end

    -- Consume pending transaction only once.
    pending = nil

    local recipe = request.recipe
    local material = request.material

    if recipe.ncCombined then

        S.AllocateCombinedPurchase(
            recipe,
            material,
            request.quantity,
            request.quote
        )

    end

    S.RecordConfirmedPurchase(
        material,
        request.quantity,
        request.quote
    )

    S.HideShoppingPriceWarning()

    local meta = Meta(recipe)

    meta.purchases =
        (meta.purchases or 0) + 1

    local quote = Number(request.quote)

    if quote and quote > 0 then

        meta.spent =
            (meta.spent or 0) + quote

        Debug(
            "Recorded purchase: " ..
            Format(quote)
        )

    else

        meta.unpriced =
            (meta.unpriced or 0) + 1

        Debug(
            "Purchase recorded without price."
        )
    end

    prices[request.id] = nil

    Debug(
        "Success event: " .. event
    )

    if Settings().autoNext ~= false then

        nextSearch = {
            recipe = recipe,
            material = material,
            id = request.id,
            earliest = GetTime() + 1,
            expires = GetTime() + 30
        }
    end

    if AuctionVisible() then
        AH.Refresh()
    end
end

local function RecordWonNotification(
    name,
    quantity
)
    if not pending
        or not pending.confirmed then

        return
    end

    if type(name) ~= "string"
        or not Number(quantity) then

        return
    end

    local expected = pending.name

    if type(expected) ~= "string" then
        expected = pending.material.name
    end

    if type(expected) ~= "string" then
        return
    end

    if name:lower() ~= expected:lower() then
        return
    end

    RecordPurchase(
        "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION",
        pending.id,
        quantity
    )
end

-- ================================================================
-- BLIZZARD AUCTION HOOKS
-- ================================================================

local function InstallHooks()
    if installed
        or not C_AuctionHouse
        or not hooksecurefunc then

        return
    end

    if not C_AuctionHouse.StartCommoditiesPurchase
        or not C_AuctionHouse.ConfirmCommoditiesPurchase then

        return
    end

    installed = true

    hooksecurefunc(
        C_AuctionHouse,
        "StartCommoditiesPurchase",
        StartPurchase
    )

    hooksecurefunc(
        C_AuctionHouse,
        "ConfirmCommoditiesPurchase",
        ConfirmPurchase
    )

    if C_AuctionHouse.CancelCommoditiesPurchase then

        hooksecurefunc(
            C_AuctionHouse,
            "CancelCommoditiesPurchase",
            function()

                if pending
                    and not pending.confirmed then

                    pending = nil
                end
            end
        )
    end

    for _, name in ipairs({
        "SearchForItemKeys",
        "SendSearchQuery",
        "SendBrowseQuery"
    }) do

        if type(C_AuctionHouse[name]) == "function" then

            hooksecurefunc(
                C_AuctionHouse,
                name,
                function()
                    nextSearch = nil
                end
            )
        end
    end
end

-- ================================================================
-- EVENTS
-- ================================================================

local events = CreateFrame("Frame")

for _, event in ipairs({
    "PLAYER_LOGIN",
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "COMMODITY_PRICE_UPDATED",
    "COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASED",
    "COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION"
}) do

    pcall(
        events.RegisterEvent,
        events,
        event
    )
end

events:SetScript("OnEvent", function(_, event, a, b)

    if event == "PLAYER_LOGIN" then

        C_Timer.After(0, function()
        end)

        InstallHooks()

    elseif event == "AUCTION_HOUSE_SHOW" then

        prices = {}
        pending = nil
        nextSearch = nil

        InstallHooks()

    elseif event == "AUCTION_HOUSE_CLOSED" then

        prices = {}
        nextSearch = nil

        if pending and not pending.confirmed then
            pending = nil
        end

    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"
        or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then

        if AuctionVisible() then
            ReadPrices()
            AH.Refresh()
        end

    elseif event == "COMMODITY_PRICE_UPDATED" then

        if pending and not pending.confirmed then

            pending.quote = Number(b)

            S.CheckShoppingPrice(
                pending.id,
                pending.quantity,
                pending.quote
            )

            if pending.quote then

                Debug(
                    "Purchase quote: " ..
                    Format(pending.quote)
                )
            end
        end

    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then

        if pending and not pending.confirmed then

            pending.quote = nil

            S.HideShoppingPriceWarning()
        end

    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then

        RecordPurchase(event)

    elseif event == "COMMODITY_PURCHASED" then

        if Number(a) and Number(b) then
            RecordPurchase(event, a, b)
        end

    elseif event == "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION" then

        RecordWonNotification(a, b)

    elseif event == "COMMODITY_PURCHASE_FAILED" then

        pending = nil
        nextSearch = nil

        S.HideShoppingPriceWarning()

        Debug("Purchase failed.")
    end
end)

-- ================================================================
-- LIVE UPDATES
-- ================================================================

C_Timer.NewTicker(0.5, function()

    -- NC_RC3_PRICE_IDLE_GUARD

    -- Synchronize the crafting price only when
    -- an actual crafting order is visible.
    --
    -- Auction House refresh handles its own
    -- price synchronization.

    if S.GetCurrentForm() then

        local recipe =
            (S.GetShoppingViewRecipe or S.GetTrackedRecipe)()

        if recipe then

            SyncPrice(recipe)

        end

    end

    if pending
        and GetTime() - pending.time > 30 then

        pending = nil
    end

    TryNext()
end)

-- ================================================================
-- SHOPPING COMMANDS
-- ================================================================

local previous = SlashCmdList.NEWCRAFTSHOPPING

SlashCmdList.NEWCRAFTSHOPPING = function(message, ...)

    local command = (message or "")
        :lower()
        :match("^%s*(.-)%s*$")

    if command == "auto on"
        or command == "auto off" then

        Settings().autoNext =
            command == "auto on"

        if not Settings().autoNext then
            nextSearch = nil
        end

        Print(
            "Auto Search Next: " ..
            (
                Settings().autoNext
                and GREEN .. "ON"
                or ORANGE .. "OFF"
            ) ..
            RESET
        )

    elseif command == "summary" then

        local recipe = (S.GetShoppingViewRecipe or S.GetTrackedRecipe)()

        if not recipe then

            Print("No tracked recipe.")

            return
        end

        local meta = Meta(recipe)

        Print(
            "Recorded purchase quotes: " ..
            Format(meta.spent or 0)
        )

        Print(
            "Purchases recorded: " ..
            (meta.purchases or 0) ..
            "; unpriced: " ..
            (meta.unpriced or 0)
        )

    elseif command == "debug on"
        or command == "debug off" then

        if NC.SetDeveloperMode then
            NC.SetDeveloperMode(command == "debug on")
        end


    elseif previous then

        previous(message, ...)
    end
end

-- ================================================================
-- VERSION STATUS
-- ================================================================

local previousNCO = SlashCmdList.NEWCRAFTORDERPLUS

SlashCmdList.NEWCRAFTORDERPLUS = function(message, ...)

    local command = (message or "")
        :lower()
        :match("^%s*(.-)%s*$")

    if command == "catalogstatus"
        or command == "catalog" then

        local pve, pvp =
            NC.GetCatalogCounts()

        Print("Version: " .. VERSION)

        Print("PvE recipes: " .. pve)

        Print("PvP recipes: " .. pvp)

        Print(
            "Total recipes: " ..
            (pve + pvp)
        )

        Print(
            "Crafter contacts: " ..
            #NC.GetCatalogContacts()
        )

    elseif previousNCO then

        previousNCO(message, ...)
    end
end
