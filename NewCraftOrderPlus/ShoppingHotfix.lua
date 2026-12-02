
local ADDON_NAME, NC = ...
local Shopping = NC.Shopping

local QUALITY_ICON_SIZE = 30
local quantityHooked = false
local synchronizing = false

local function SafeCall(func, ...)
    if type(func) ~= "function" then
        return nil
    end

    local ok, result = pcall(func, ...)

    if ok then
        return result
    end
end

function Shopping.GetQualityMarkup(material)
    return ""
end

local function SetQualityAtlas(texture, info)
    if type(info) ~= "table" then
        return false
    end

    for _, key in ipairs({
        "icon",
        "iconInventory",
        "iconSmall"
    }) do
        local atlas = info[key]

        if type(atlas) == "string" and atlas ~= "" then
            local valid = true

            if C_Texture and C_Texture.GetAtlasInfo then
                valid = SafeCall(
                    C_Texture.GetAtlasInfo, atlas
                ) ~= nil
            end

            if valid then
                local ok = pcall(
                    texture.SetAtlas,
                    texture,
                    atlas,
                    false
                )

                if ok then
                    texture:SetSize(
                        QUALITY_ICON_SIZE,
                        QUALITY_ICON_SIZE
                    )
                    return true
                end
            end
        end
    end

    return false
end

local function UpdateQualityIcon(row)
    if not row.NewCraftQualityIcon then
        local icon = row:CreateTexture(nil, "OVERLAY")

        icon:SetPoint(
            "RIGHT", row.Search, "LEFT", -5, 0
        )

        icon:SetSize(
            QUALITY_ICON_SIZE,
            QUALITY_ICON_SIZE
        )

        row.NewCraftQualityIcon = icon

        local label = row:CreateFontString(
            nil, "OVERLAY", "GameFontNormal"
        )

        label:SetPoint(
            "CENTER", icon, "CENTER", 0, 0
        )

        row.NewCraftQualityLabel = label

        row.Name:SetWidth(180)
        row.Name:ClearAllPoints()
        row.Name:SetPoint(
            "TOPLEFT", row, "TOPLEFT", 50, -7
        )

        row.Quantity:ClearAllPoints()
        row.Quantity:SetPoint(
            "TOPLEFT", row, "TOPLEFT", 50, -23
        )

        row.Price:ClearAllPoints()
        row.Price:SetPoint(
            "TOPLEFT", row, "TOPLEFT", 50, -39
        )

        row.Quantity:SetWidth(180)
        row.Price:SetWidth(180)
    end

    local icon = row.NewCraftQualityIcon
    local label = row.NewCraftQualityLabel

    icon:Hide()
    label:Hide()

    local material = row.Material

    if not row:IsShown()
        or not material
        or not material.itemID then
        return
    end

    local info = Shopping.GetQualityInfo(
        material.itemID
    )

    if SetQualityAtlas(icon, info) then
        icon:Show()
    elseif material.quality then
        label:SetText(
            "Q" .. tostring(material.quality)
        )
        label:Show()
    end
end

local function IsSpark(material)
    if not material or not material.manual then
        return false
    end

    local name = tostring(
        material.name or ""
    ):lower()

    return name == "spark"
end

local function UpdateSparkDescription(row)
    local material = row.Material

    if not row:IsShown()
        or not IsSpark(material) then
        return
    end

    local missing = Shopping.GetMissing(material)

    if missing == 0 then
        row.Price:SetText(
            "|cFF999999Add in Crafting Orders|r"
        )
    end
end

local function InstallSparkTooltip(row)
    if row.NewCraftSparkTooltipHooked then
        return
    end

    row:HookScript("OnEnter", function(self)
        local material = self.Material

        if not IsSpark(material) then
            return
        end

        GameTooltip:SetOwner(
            self, "ANCHOR_RIGHT"
        )

        GameTooltip:SetText(
            material.name or "Spark",
            1, 0.82, 0
        )

        GameTooltip:AddLine(
            "This reagent must be added manually to your crafting order.",
            1, 1, 1, true
        )

        GameTooltip:Show()
    end)

    row.NewCraftSparkTooltipHooked = true
end

local function AdjustShoppingLayout()
    local panel = _G.NewCraftShoppingPanel

    if not panel then
        return
    end

    for _, row in ipairs({
        panel:GetChildren()
    }) do
        if row.Name
            and row.Quantity
            and row.Price
            and row.Search then

            -- NC_RC3_NO_QUALITY_ICON_FLICKER
            -- Compact Shopping owns material row visuals.
            UpdateSparkDescription(row)
            InstallSparkTooltip(row)
        end
    end

    if panel.Footer then
        panel.Footer:SetText(
            "|cFF999999NewCraft+ v"
            .. NC.Config.Version
            .. "|r"
        )
    end
end

local function FindTrackedMaterial(itemID)
    local recipe = (Shopping.GetShoppingViewRecipe or Shopping.GetTrackedRecipe)()

    if not recipe
        or type(recipe.materials) ~= "table" then
        return nil
    end

    for _, material in ipairs(recipe.materials) do
        if material.itemID == itemID
            and not material.manual then
            return material
        end
    end
end

local function SynchronizeQuantity(display, quantity)
    if synchronizing then
        return
    end

    quantity = tonumber(quantity)

    if not quantity or quantity < 1 then
        return
    end

    local auction = _G.AuctionHouseFrame

    if not auction or not auction:IsVisible() then
        return
    end

    if auction.BuyDialog
        and auction.BuyDialog:IsShown() then
        return
    end

    local frame = auction.CommoditiesBuyFrame

    if not frame
        or frame.BuyDisplay ~= display
        or not display:IsVisible() then
        return
    end

    local list = frame.ItemList

    if not list
        or type(list.SetQuantitySelected)
            ~= "function" then
        return
    end

    local itemID = SafeCall(
        display.GetItemID,
        display
    )

    if not itemID or list.itemID ~= itemID then
        return
    end

    local material = FindTrackedMaterial(itemID)

    if not material then
        return
    end

    local missing = Shopping.GetMissingToBuy(
        material
    )

    if not missing or missing < 1 then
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

    if quantity ~= math.min(missing, available) then
        return
    end

    if SafeCall(
        display.GetQuantitySelected,
        display
    ) ~= quantity then
        return
    end

    if list.quantitySelected == quantity then
        return
    end

    synchronizing = true

    pcall(
        list.SetQuantitySelected,
        list,
        quantity
    )

    synchronizing = false
end

local function InstallQuantityHotfix()
    if quantityHooked then
        return
    end

    local auction = _G.AuctionHouseFrame
    local frame = auction and auction.CommoditiesBuyFrame
    local display = frame and frame.BuyDisplay

    if not display
        or type(display.SetQuantitySelected)
            ~= "function" then
        return
    end

    hooksecurefunc(
        display,
        "SetQuantitySelected",
        SynchronizeQuantity
    )

    quantityHooked = true
end

local events = CreateFrame("Frame")

events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("ADDON_LOADED")

events:SetScript("OnEvent", function(self, event, ...)
    if event == "AUCTION_HOUSE_SHOW" then

        InstallQuantityHotfix()

        C_Timer.After(0.4, function()
            InstallQuantityHotfix()
            AdjustShoppingLayout()
        end)

        C_Timer.After(
            1.2,
            AdjustShoppingLayout
        )

    elseif event == "ADDON_LOADED" then

        local addonName = ...

        if addonName == "Blizzard_AuctionHouseUI" then
            C_Timer.After(
                0,
                InstallQuantityHotfix
            )
        end
    end
end)

if NC.AuctionHouse
    and type(NC.AuctionHouse.Refresh)
        == "function" then

    hooksecurefunc(
        NC.AuctionHouse,
        "Refresh",
        AdjustShoppingLayout
    )
end
