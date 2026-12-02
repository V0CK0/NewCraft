
local ADDON_NAME, NC = ...

NC.AuctionHouse = {}

local AH = NC.AuctionHouse
local Shopping = NC.Shopping

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local ORANGE = "|cFFFFB74D"
local GRAY = "|cFF999999"
local RESET = "|r"

local panel
local rows = {}
local prices = {}
local priceLifetime = 180

local PAGE_SIZE = 6
local currentPage = 1

local auctionSession = 0
local quantityHooked = false
local pendingQuantity

local function Print(message)
    print(
        GOLD .. "[NewCraft+]" ..
        RESET .. " " .. tostring(message)
    )
end

local function SafeCall(func, ...)
    if type(func) ~= "function" then
        return nil
    end

    local success, result = pcall(func, ...)

    if success then
        return result
    end

    return nil
end

local function CreateText(parent, font, x, y)
    local text = parent:CreateFontString(
        nil, "OVERLAY",
        font or "GameFontHighlightSmall"
    )

    text:SetPoint(
        "TOPLEFT", parent, "TOPLEFT", x, y
    )

    text:SetJustifyH("LEFT")

    return text
end

local function CreateButton(parent, text, width, height)
    local button = CreateFrame(
        "Button", nil, parent, "BackdropTemplate"
    )

    button:SetSize(width, height)

    button:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1
    })

    button:SetBackdropColor(0.94, 0.77, 0.06, 1)
    button:SetBackdropBorderColor(0.94, 0.77, 0.06, 1)

    button.Text = button:CreateFontString(
        nil, "OVERLAY", "GameFontNormalSmall"
    )

    button.Text:SetPoint("CENTER")
    button.Text:SetTextColor(0.05, 0.05, 0.05)
    button.Text:SetText(text)

    button:SetScript("OnEnable", function(self)
        self:SetAlpha(1)
    end)

    button:SetScript("OnDisable", function(self)
        self:SetAlpha(0.45)
    end)

    return button
end

local function CreateSeparator(parent)
    local line = parent:CreateTexture(nil, "ARTWORK")

    line:SetColorTexture(0.35, 0.29, 0.10, 1)
    line:SetHeight(1)

    return line
end

local function SetPosition(region, parent, x, y)
    region:ClearAllPoints()

    region:SetPoint(
        "TOPLEFT", parent, "TOPLEFT", x, -y
    )
end

-- ================================================================
-- TRACKED MATERIALS
-- ================================================================

local function FindMaterial(itemID)
    local recipe = (Shopping.GetShoppingViewRecipe or Shopping.GetTrackedRecipe)()

    if not recipe then
        return nil
    end

    for _, material in ipairs(recipe.materials) do

        if material.itemID == itemID
            and not material.manual then

            return material
        end
    end

    return nil
end

local function UpdateBrowsePrices()
    local results = SafeCall(
        C_AuctionHouse.GetBrowseResults
    )

    if type(results) ~= "table" then
        return
    end

    for _, result in ipairs(results) do

        local itemID =
            result.itemKey
            and result.itemKey.itemID

        local price = tonumber(result.minPrice)
        local available = tonumber(result.totalQuantity)

        if itemID
            and FindMaterial(itemID)
            and price
            and price > 0 then

            prices[itemID] = {
                unitPrice = price,
                available = available,
                timestamp = GetTime()
            }
        end
    end
end

local function GetMaterialEstimate(material)
    local missing = Shopping.GetMissingToBuy(material)

    if missing == 0 then
        return 0
    end

    if not missing
        or not material.itemID
        or not Shopping.CanSearch(material) then

        return nil
    end

    local price = prices[material.itemID]

    if not price then
        return nil
    end

    if GetTime() - price.timestamp > priceLifetime then
        return nil
    end

    if not price.available
        or price.available < missing then

        return nil
    end

    return math.floor(price.unitPrice * missing)
end

-- ================================================================
-- SMART AUCTION SEARCH
-- ================================================================

local function SearchItems(materials, quiet)
    local auction = _G.AuctionHouseFrame

    if not auction or not auction:IsVisible() then
        return false
    end

    if auction.BuyDialog
        and auction.BuyDialog:IsShown() then

        if not quiet then
            Print("Finish the current purchase first.")
        end

        return false
    end

    if not C_AuctionHouse.SearchForItemKeys
        or not C_AuctionHouse.MakeItemKey then

        Print("Auction search API unavailable.")
        return false
    end

    if C_AuctionHouse.IsThrottledMessageSystemReady
        and not C_AuctionHouse.IsThrottledMessageSystemReady() then

        if not quiet then
            Print("Auction House is busy. Try again.")
        end

        return false
    end

    local keys = {}
    local seen = {}

    for _, material in ipairs(materials) do

        local missing = Shopping.GetMissingToBuy(material)
        local searchable = Shopping.CanSearch(material)

        if missing
            and missing > 0
            and searchable
            and not seen[material.itemID]
            and #keys < 100 then

            local key = SafeCall(
                C_AuctionHouse.MakeItemKey,
                material.itemID
            )

            if key then

                seen[material.itemID] = true

                keys[#keys + 1] = key
            end
        end
    end

    if #keys == 0 then

        if not quiet then
            Print("No searchable missing materials.")
        end

        return false
    end

    local sorts = {}

    if Enum.AuctionHouseSortOrder
        and Enum.AuctionHouseSortOrder.Price then

        sorts[1] = {
            sortOrder = Enum.AuctionHouseSortOrder.Price,
            reverseSort = false
        }
    end

    local success, errorMessage = pcall(function()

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
            keys,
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

    if not success then

        Print(RED .. "Auction search failed." .. RESET)
        Print(tostring(errorMessage))

        return false
    end

    return true
end

function AH.SearchAll(quiet)
    local recipe = (Shopping.GetShoppingViewRecipe or Shopping.GetTrackedRecipe)()

    if not recipe then
        return false
    end

    return SearchItems(recipe.materials, quiet)
end

-- ================================================================
-- SMART QUANTITY
-- ================================================================

local function TryAutoQuantity()
    if not pendingQuantity then
        return
    end

    if pendingQuantity.session ~= auctionSession
        or GetTime() > pendingQuantity.expires then

        pendingQuantity = nil

        return
    end

    local auction = _G.AuctionHouseFrame
    local frame = auction and auction.CommoditiesBuyFrame
    local display = frame and frame.BuyDisplay

    if not auction
        or not auction:IsVisible()
        or not display
        or not display:IsVisible() then

        return
    end

    if auction.BuyDialog
        and auction.BuyDialog:IsShown() then

        pendingQuantity = nil

        return
    end

    local itemID = SafeCall(
        display.GetItemID,
        display
    )

    if itemID ~= pendingQuantity.itemID then

        pendingQuantity = nil

        return
    end

    local currentQuantity = SafeCall(
        display.GetQuantitySelected,
        display
    )

    if currentQuantity ~= 1 then

        pendingQuantity = nil

        return
    end

    if display.resultsLoaded ~= true then
        return
    end

    local material = FindMaterial(itemID)

    if not material then

        pendingQuantity = nil

        return
    end

    local missing = Shopping.GetMissingToBuy(material)

    if not missing or missing < 1 then

        pendingQuantity = nil

        return
    end

    local available = SafeCall(
        C_AuctionHouse.GetCommoditySearchResultsQuantity,
        itemID
    )

    if type(available) ~= "number"
        or available <= 0 then

        return
    end

    local quantity = math.min(
        missing,
        available
    )

    pendingQuantity = nil

    SafeCall(
        display.SetQuantitySelected,
        display,
        quantity
    )
end

local function InstallQuantityHook()
    if quantityHooked then
        return
    end

    local auction = _G.AuctionHouseFrame
    local frame = auction and auction.CommoditiesBuyFrame

    if not frame
        or type(frame.SetItemIDAndPrice)
            ~= "function" then

        return
    end

    hooksecurefunc(
        frame,
        "SetItemIDAndPrice",
        function(self, itemID)

            pendingQuantity = nil

            local material = FindMaterial(itemID)

            if not material then
                return
            end

            local missing = Shopping.GetMissingToBuy(material)

            if not missing or missing < 1 then
                return
            end

            pendingQuantity = {
                itemID = itemID,
                expires = GetTime() + 5,
                session = auctionSession
            }

            local request = pendingQuantity

            C_Timer.After(0.1, function()

                if pendingQuantity == request then
                    TryAutoQuantity()
                end
            end)
        end
    )

    quantityHooked = true
end

-- ================================================================
-- MATERIAL ROW
-- ================================================================

local function CreateMaterialRow(parent, index)
    local row = CreateFrame(
        "Frame", nil, parent, "BackdropTemplate"
    )

    row.NCIIndex = index

    row:SetSize(352, 58)

    row:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        14,
        -110 - ((index - 1) * 63)
    )

    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8"
    })

    row:SetBackdropColor(0.10, 0.10, 0.12, 1)

    row.Icon = row:CreateTexture(
        nil, "ARTWORK"
    )

    row.Icon:SetSize(36, 36)
    row.Icon:SetPoint("LEFT", row, "LEFT", 7, 0)
    row.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.Name = CreateText(
        row, "GameFontNormalSmall", 50, -7
    )

    row.Name:SetWidth(218)
    row.Name:SetWordWrap(false)

    row.Quantity = CreateText(
        row, "GameFontHighlightSmall", 50, -23
    )

    row.Quantity:SetWidth(218)
    row.Quantity:SetWordWrap(false)

    row.Price = CreateText(
        row, "GameFontHighlightSmall", 50, -39
    )

    row.Price:SetWidth(218)
    row.Price:SetWordWrap(false)

    row.Search = CreateButton(
        row, "SEARCH", 72, 27
    )

    row.Search:SetPoint(
        "RIGHT", row, "RIGHT", -7, 0
    )

    row.Search:SetScript("OnClick", function()

        if row.Material then
            SearchItems({row.Material})
        end
    end)

    row:EnableMouse(true)

    row:SetScript("OnEnter", function(self)

        local material = self.Material

        if not material then
            return
        end

        GameTooltip:SetOwner(
            self, "ANCHOR_RIGHT"
        )

        if material.itemID then

            GameTooltip:SetItemByID(
                material.itemID
            )

        elseif material.currencyID
            and GameTooltip.SetCurrencyByID then

            GameTooltip:SetCurrencyByID(
                material.currencyID
            )

        else

            GameTooltip:SetText(
                material.name or "Special reagent"
            )

            GameTooltip:AddLine(
                "Select the appropriate reagent in Crafting Orders.",
                1, 1, 1, true
            )
        end

        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row:Hide()

    return row
end

local function CreateSummaryRow(parent, label, y, font)
    local name = CreateText(
        parent,
        font or "GameFontHighlightSmall",
        10,
        -y
    )

    name:SetText(label)

    local value = parent:CreateFontString(
        nil,
        "OVERLAY",
        font or "GameFontHighlightSmall"
    )

    value:SetPoint(
        "TOPRIGHT",
        parent,
        "TOPRIGHT",
        -10,
        -y
    )

    value:SetJustifyH("RIGHT")

    return value
end

-- ================================================================
-- AUCTION HOUSE PANEL
-- ================================================================

local function CreatePanel()
    if panel then
        return panel
    end

    local auction = _G.AuctionHouseFrame

    if not auction then
        return nil
    end

    panel = CreateFrame(
        "Frame",
        "NewCraftShoppingPanel",
        auction,
        "BackdropTemplate"
    )

    panel:SetSize(380, 730)

    panel:SetPoint(
        "TOPLEFT",
        auction,
        "TOPRIGHT",
        12,
        0
    )

    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)

    panel:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1
    })

    panel:SetBackdropColor(0.045, 0.045, 0.055, 0.98)
    panel:SetBackdropBorderColor(0.94, 0.77, 0.06, 1)

    panel:SetMovable(true)
    panel:EnableMouse(true)

    local header = CreateFrame(
        "Frame", nil, panel
    )

    header:SetPoint(
        "TOPLEFT", panel, "TOPLEFT", 0, 0
    )

    header:SetSize(380, 55)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")

    header:SetScript("OnDragStart", function()
        panel:StartMoving()
    end)

    header:SetScript("OnDragStop", function()
        panel:StopMovingOrSizing()
    end)

    panel.Title = CreateText(
        header, "GameFontNormalLarge", 14, -13
    )

    panel.Title:SetText(
        GOLD .. "NewCraft+ Smart Shopping" .. RESET
    )

    panel.RecipeName = CreateText(
        panel, "GameFontHighlightSmall", 14, -38
    )

    panel.RecipeName:SetWidth(352)
    panel.RecipeName:SetWordWrap(false)

    panel.ProgressText = CreateText(
        panel, "GameFontHighlightSmall", 14, -65
    )

    panel.ProgressBar = CreateFrame(
        "StatusBar", nil, panel
    )

    panel.ProgressBar:SetSize(352, 8)

    panel.ProgressBar:SetPoint(
        "TOPLEFT", panel, "TOPLEFT", 14, -84
    )

    panel.ProgressBar:SetStatusBarTexture(
        "Interface\\Buttons\\WHITE8X8"
    )

    panel.ProgressBar:SetStatusBarColor(
        0.94, 0.77, 0.06
    )

    panel.ProgressBar:SetMinMaxValues(0, 1)

    local progressBackground =
        panel.ProgressBar:CreateTexture(
            nil, "BACKGROUND"
        )

    progressBackground:SetAllPoints()

    progressBackground:SetColorTexture(
        0.18, 0.18, 0.18, 1
    )

    for i = 1, PAGE_SIZE do
        rows[i] = CreateMaterialRow(panel, i)
    end

    panel.Previous = CreateButton(
        panel, "<", 26, 22
    )

    panel.Next = CreateButton(
        panel, ">", 26, 22
    )

    panel.PageText = panel:CreateFontString(
        nil, "OVERLAY", "GameFontHighlightSmall"
    )

    panel.Previous:SetScript("OnClick", function()

        currentPage = math.max(
            1,
            currentPage - 1
        )

        AH.Refresh()
    end)

    panel.Next:SetScript("OnClick", function()

        currentPage = currentPage + 1

        AH.Refresh()
    end)

    panel.Summary = CreateFrame(
        "Frame", nil, panel, "BackdropTemplate"
    )

    panel.Summary:SetSize(352, 96)

    panel.Summary:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8"
    })

    panel.Summary:SetBackdropColor(
        0.13, 0.11, 0.065, 1
    )

    panel.Summary.Title = CreateText(
        panel.Summary,
        "GameFontNormalSmall",
        10,
        -9
    )

    panel.Summary.Title:SetText(
        GOLD .. "SHOPPING SUMMARY" .. RESET
    )

    panel.Summary.Materials = CreateSummaryRow(
        panel.Summary,
        "Missing materials",
        29
    )

    panel.Summary.Purchased = CreateSummaryRow(
        panel.Summary,
        "Purchases (quoted)",
        46
    )

    panel.Summary.Line = CreateSeparator(
        panel.Summary
    )

    panel.Summary.Line:SetPoint(
        "TOPLEFT",
        panel.Summary,
        "TOPLEFT",
        10,-63
    )

    panel.Summary.Line:SetPoint(
        "TOPRIGHT",
        panel.Summary,
        "TOPRIGHT",
        -10,-63
    )

    panel.Summary.Total = CreateSummaryRow(
        panel.Summary,
        "Estimated shopping total",
        74,
        "GameFontNormal"
    )

    panel.EstimateNote = CreateText(
        panel,
        "GameFontHighlightSmall",
        14,
        0
    )

    panel.EstimateNote:SetWidth(352)

    panel.EstimateNote:SetText(
        GRAY ..
        "Estimates based on recent auction results."
        .. RESET
    )

    panel.CompleteText = CreateText(
        panel,
        "GameFontNormalSmall",
        14,
        0
    )

    panel.CompleteText:SetWidth(352)

    panel.CompleteText:SetText(
        GREEN ..
        "Materials collected! Return to Crafting Orders."
        .. RESET
    )

    panel.SearchAll = CreateButton(
        panel,
        "Search Missing Materials",
        352,
        32
    )

    panel.SearchAll:SetScript("OnClick", function()
        AH.SearchAll(false)
    end)

    panel.Clear = CreateButton(
        panel,
        "Clear & Untrack Recipe",
        352,
        25
    )

    panel.Clear:SetBackdropColor(
        0.20, 0.20, 0.22, 1
    )

    panel.Clear:SetBackdropBorderColor(
        0.35, 0.35, 0.35, 1
    )

    panel.Clear.Text:SetTextColor(
        1, 1, 1
    )

    panel.Clear:SetScript(
        "OnClick",
        Shopping.Clear
    )

    panel.Footer = panel:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )

    panel.Footer:SetPoint(
        "BOTTOM", panel, "BOTTOM", 0, 8
    )

    panel.Footer:SetText(
        GRAY ..
        "NewCraft+ v" ..
        (
            (NC.PatchNotesData
            and NC.PatchNotesData[1]
            and NC.PatchNotesData[1].version == "1.0.2"
            and "1.0.2")
            or NC.Config.Version
        ) ..
        RESET
    )

    -- NC102_DISPLAY_VERSION_FOOTER

    panel:Hide()

    return panel
end

-- ================================================================
-- MATERIAL UPDATE
-- ================================================================

local function UpdateMaterialRow(row, material)
    row.Material = material

    local name, icon =
        Shopping.GetMaterialDisplay(material)

    -- NEWCRAFT SMART ICON CACHE

    if row.NCStableMaterial == material
        and row.NCStableIcon
        and (not icon or icon == 134400) then

        icon = row.NCStableIcon

    end

    if row.NCStableIcon ~= icon
        or not row.Icon:GetTexture() then

        row.Icon:SetTexture(icon)

        row.NCStableIcon = icon

    end

    row.NCStableMaterial = material

    row.Name:SetText(
        name .. Shopping.GetQualityMarkup(material)
    )

    local owned = Shopping.GetOwned(material)
    local missing = Shopping.GetMissing(material)

    local canSearch, reason =
        Shopping.CanSearch(material)

    local estimate =
        GetMaterialEstimate(material)

    row.Price:SetText("")

    row.Search:SetBackdropColor(
        0.94, 0.77, 0.06, 1
    )

    if owned == nil then

        if material.manual then

            row.Quantity:SetText(
                ORANGE ..
                "Select reagent manually" ..
                RESET
            )

            row.Price:SetText(
                GRAY ..
                "Check in Crafting Orders" ..
                RESET
            )

            row.Search.Text:SetText("MANUAL")

        else

            row.Quantity:SetText(
                GRAY ..
                "Quantity unavailable" ..
                RESET
            )

            row.Search.Text:SetText("WAIT")
        end

        row.Search:Disable()

    elseif missing == 0 then

        row.Quantity:SetText(
            GREEN ..
            owned ..
            "/" ..
            material.required ..
            " - Collected" ..
            RESET
        )

        if material.manual then

            row.Price:SetText(
                GRAY ..
                "Select reagent in Crafting Orders" ..
                RESET
            )

        else

            row.Price:SetText(
                GRAY ..
                "No purchase required" ..
                RESET
            )
        end

        row.Search.Text:SetText("DONE")

        row.Search:SetBackdropColor(
            0.25, 0.65, 0.38, 1
        )

        row.Search:Disable()

    else

        row.Quantity:SetText(
            RED ..
            owned ..
            "/" ..
            material.required ..
            " - Missing " ..
            missing ..
            RESET
        )

        if canSearch then

            row.Search.Text:SetText("SEARCH")
            row.Search:Enable()

            if estimate ~= nil then

                row.Price:SetText(
                    GOLD ..
                    "~ " ..
                    Shopping.FormatMoney(estimate) ..
                    RESET
                )

            else

                row.Price:SetText(
                    GRAY ..
                    "Price unavailable - search" ..
                    RESET
                )
            end

        else

            row.Search.Text:SetText("MANUAL")
            row.Search:Disable()

            if reason == "Loading..." then
                row.Search.Text:SetText("WAIT")
            end

            row.Price:SetText(
                ORANGE ..
                tostring(reason or "Manual reagent") ..
                RESET
            )
        end
    end

    row:Show()
end

-- ================================================================
-- ORDER COST SUMMARY
-- ================================================================

local function UpdateSummary(recipe)

    local known, unknown = 0, 0

    for _, material in ipairs(recipe.materials) do

        if Shopping.GetMissingToBuy(material) ~= 0 then

            local estimate =
                GetMaterialEstimate(material)

            if estimate ~= nil then

                known = known + estimate

            else

                unknown = unknown + 1

            end

        end

    end

    local amount =
        Shopping.FormatMoney(known)

    panel.Summary.Materials:SetText(

        unknown > 0
        and ORANGE .. amount .. " + ?" .. RESET
        or amount

    )

    panel.Summary.Purchased:SetText(

        GRAY .. "None recorded" .. RESET

    )

    panel.Summary.Total:SetText(

        unknown > 0
        and ORANGE .. amount .. " + ?" .. RESET
        or GOLD .. "~ " .. amount .. RESET

    )

end

-- ================================================================
-- REFRESH
-- ================================================================

function AH.Refresh()
    local auction = _G.AuctionHouseFrame
    local recipe = (Shopping.GetShoppingViewRecipe or Shopping.GetTrackedRecipe)()

    if not auction
        or not auction:IsVisible()
        or not recipe then

        if panel then
            panel:Hide()
        end

        return
    end

    CreatePanel()

    if not panel then
        return
    end

    local materials = recipe.materials
    local total = #materials

    local completed = 0
    local searchable = 0

    for _, material in ipairs(materials) do

        local missing =
            Shopping.GetMissing(material)

        if missing == 0 then

            completed = completed + 1

        elseif (Shopping.GetMissingToBuy(material) or 0) > 0
            and Shopping.CanSearch(material) then

            searchable = searchable + 1
        end
    end

    local allCollected =
        total > 0 and completed == total

    panel.RecipeName:SetText(
        "|cFFA335EE" ..
        tostring(recipe.name or "Tracked recipe") ..
        RESET
    )

    panel.ProgressText:SetText(
        "Material collection: " ..
        GOLD ..
        completed ..
        "/" ..
        total ..
        RESET
    )

    panel.ProgressBar:SetValue(
        total > 0
        and completed / total
        or 0
    )

    if allCollected then

        panel.ProgressBar:SetStatusBarColor(
            0.33, 0.87, 0.53
        )

        if not recipe.completed and not recipe.ncCombined then

            recipe.completed = true

            Print(
                GREEN ..
                "Required materials collected! " ..
                RESET ..
                "Verify the order in Crafting Orders."
            )
        end

    else

        panel.ProgressBar:SetStatusBarColor(
            0.94, 0.77, 0.06
        )

        recipe.completed = false
    end

    local pages = math.max(
        1,
        math.ceil(total / PAGE_SIZE)
    )

    currentPage = math.max(
        1,
        math.min(currentPage, pages)
    )

    local firstIndex =
        ((currentPage - 1) * PAGE_SIZE) + 1

    local visibleRows = 0

    for i = 1, PAGE_SIZE do

        local material =
            materials[firstIndex + i - 1]

        if material then

            UpdateMaterialRow(
                rows[i],
                material
            )

            visibleRows = visibleRows + 1

        else

            rows[i]:Hide()
        end
    end

    local offset =
        110 + visibleRows * 63

    SetPosition(
        panel.Previous, panel, 14, offset
    )

    panel.Next:ClearAllPoints()

    panel.Next:SetPoint(
        "TOPRIGHT",
        panel,
        "TOPRIGHT",
        -14,
        -offset
    )

    panel.PageText:ClearAllPoints()

    panel.PageText:SetPoint(
        "TOP",
        panel,
        "TOP",
        0,
        -offset - 5
    )

    panel.PageText:SetText(
        currentPage .. " / " .. pages
    )

    panel.Previous:SetShown(pages > 1)
    panel.Next:SetShown(pages > 1)
    panel.PageText:SetShown(pages > 1)

    panel.Previous:SetEnabled(currentPage > 1)
    panel.Next:SetEnabled(currentPage < pages)

    if pages > 1 then
        offset = offset + 30
    end

    SetPosition(
        panel.Summary, panel, 14, offset
    )

    UpdateSummary(recipe)

    offset = offset + panel.Summary:GetHeight() + 8

    SetPosition(
        panel.EstimateNote, panel, 14, offset
    )

    offset = offset + 19

    panel.CompleteText:SetShown(allCollected)

    if allCollected then

        SetPosition(
            panel.CompleteText,
            panel,
            14,
            offset
        )

        offset = offset + 22
    end

    SetPosition(
        panel.SearchAll,
        panel,
        14,
        offset
    )

    if allCollected then

        panel.SearchAll.Text:SetText(
            "All Required Materials Collected"
        )

        panel.SearchAll:SetBackdropColor(
            0.33, 0.87, 0.53, 1
        )

        panel.SearchAll:Disable()

    else

        panel.SearchAll.Text:SetText(
            "Search Missing Materials"
        )

        panel.SearchAll:SetBackdropColor(
            0.94, 0.77, 0.06, 1
        )

        panel.SearchAll:SetEnabled(
            searchable > 0
        )
    end

    offset = offset + 40

    SetPosition(
        panel.Clear,
        panel,
        14,
        offset
    )

    panel:SetHeight(offset + 49)

    panel:Show()
end

-- ================================================================
-- AUCTION EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
events:RegisterEvent("COMMODITY_SEARCH_RESULTS_RECEIVED")
events:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED")
events:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")

events:SetScript("OnEvent", function(self, event, ...)

    if event == "AUCTION_HOUSE_SHOW" then

        auctionSession = auctionSession + 1

        local session = auctionSession

        prices = {}
        pendingQuantity = nil
        currentPage = 1

        InstallQuantityHook()

        C_Timer.After(0.4, function()

            if session ~= auctionSession then
                return
            end

            InstallQuantityHook()
            AH.Refresh()
        end)

        C_Timer.After(1.0, function()

            if session ~= auctionSession then
                return
            end

            local auction = _G.AuctionHouseFrame

            if auction and auction:IsVisible() then

                AH.Refresh()
                AH.SearchAll(true)
            end
        end)

    elseif event == "AUCTION_HOUSE_CLOSED" then

        auctionSession = auctionSession + 1

        prices = {}
        pendingQuantity = nil

        if panel then
            panel:Hide()
        end

    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"
        or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then

        local auction = _G.AuctionHouseFrame

        if auction and auction:IsVisible() then

            UpdateBrowsePrices()
            AH.Refresh()
        end

    elseif event == "COMMODITY_SEARCH_RESULTS_RECEIVED"
        or event == "COMMODITY_SEARCH_RESULTS_UPDATED" then

        local request = pendingQuantity

        if request then

            C_Timer.After(0.1, function()

                if pendingQuantity == request then
                    TryAutoQuantity()
                end
            end)
        end

    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then

        pendingQuantity = nil

        local auction = _G.AuctionHouseFrame
        local frame = auction and auction.CommoditiesBuyFrame

        local itemID = frame and SafeCall(
            frame.GetItemID,
            frame
        )

        if itemID then
            prices[itemID] = nil
        end

        if panel and panel:IsVisible() then
            AH.Refresh()
        end

    elseif event == "BAG_UPDATE_DELAYED"
        or event == "GET_ITEM_INFO_RECEIVED"
        or event == "CURRENCY_DISPLAY_UPDATE" then

        if panel and panel:IsVisible() then
            AH.Refresh()
        end
    end
end)

C_Timer.NewTicker(1, function()

    if panel and panel:IsVisible() then

        AH.Refresh()

        if pendingQuantity then
            TryAutoQuantity()
        end
    end
end)
