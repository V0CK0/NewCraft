local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- CATALOG CORE v0.8.1
-- ================================================================

-- ================================================================
-- NEWCRAFT+ CENTRAL RELEASE METADATA
-- ================================================================

local function NCMetadata(key)

    if C_AddOns
        and type(C_AddOns.GetAddOnMetadata) == "function" then

        return C_AddOns.GetAddOnMetadata(
            ADDON_NAME,
            key
        )

    end

    if type(GetAddOnMetadata) == "function" then

        return GetAddOnMetadata(
            ADDON_NAME,
            key
        )

    end

end

NC.IsPrivateEdition =
    NCMetadata("X-NewCraft-Edition") == "Private"

NC.Config = {
    Version = NCMetadata("Version") or "unknown",
    Discount = 50,
    Title = "NewCraft+",
    Slogan = "Craft smarter. Pay less.",
    RefreshInterval = 0.35,
    DefaultMinimumQuality = "max",

    Color = {
        Red = 241 / 255,
        Green = 196 / 255,
        Blue = 15 / 255
    }
}

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local RESET = "|r"

-- ================================================================
-- CHAT
-- ================================================================

local function Print(message)

    print(
        GOLD ..
        "[NewCraft+] " ..
        RESET ..
        tostring(message)
    )

end

-- ================================================================
-- IMPORT CATALOG
-- ================================================================

NC.Catalog = {}

if type(NC.ImportedCatalog) == "table" then

    for recipeID, entry in pairs(NC.ImportedCatalog) do

        NC.Catalog[recipeID] = entry

    end

end

-- ================================================================
-- IMPORT PVP CATALOG
-- ================================================================

if type(NC.ImportedPvPCatalog) == "table" then

    for recipeID, entry in pairs(NC.ImportedPvPCatalog) do

        local existing = NC.Catalog[recipeID]

        if not existing or existing.pvp == true then

            NC.Catalog[recipeID] = entry

        else

            Print(
                RED ..
                "Duplicate PvE/PvP recipe: " ..
                tostring(recipeID) ..
                RESET
            )

        end

    end

end

-- ================================================================
-- SAFE API
-- ================================================================

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, result = pcall(fn, ...)

    if not ok then
        return nil
    end

    if issecretvalue and issecretvalue(result) then
        return nil
    end

    return result

end

-- ================================================================
-- GET CATALOG ENTRY
-- ================================================================

function NC.GetCatalogEntry(recipeID)

    recipeID = tonumber(recipeID)

    if not recipeID then
        return nil
    end

    local entry = NC.Catalog[recipeID]

    if entry then
        return entry, false
    end

    -- Preserve local test recipes.

    local db = NewCraftOrderPlusDB

    if type(db) == "table"
        and type(db.testCatalog) == "table" then

        local testEntry = db.testCatalog[recipeID]

        if testEntry then
            return testEntry, true
        end

    end

    return nil

end

-- ================================================================
-- PVP DETECTION
-- ================================================================

function NC.IsPvPRecipe(entry)

    return type(entry) == "table"
        and entry.pvp == true

end

-- ================================================================
-- MINIMUM QUALITY
-- ================================================================

function NC.GetMinimumQualityRule(entry)

    if entry and entry.minQuality ~= nil then
        return entry.minQuality
    end

    if NC.IsPvPRecipe(entry) then
        return "none"
    end

    return NC.Config.DefaultMinimumQuality

end

-- ================================================================
-- CURRENT CRAFTING ORDER
-- ================================================================

function NC.GetCatalogForm()

    local root =
        _G.ProfessionsCustomerOrdersFrame

    local form =
        root and root.Form

    if not form then
        return nil
    end

    if not form:IsVisible()
        or not form.order
        or form.committed then

        return nil

    end

    return form

end

-- ================================================================
-- RESOLVE TARGET ITEM LEVEL
-- ================================================================

local function Resolve(entry, form)

    if not form
        or not form.order
        or not form.transaction then

        return nil, "Recipe preview unavailable"

    end

    if tonumber(form.order.spellID) ~= entry.recipeID then

        return nil, "Different recipe selected"

    end

    -- Calculate the maximum available item quality.

    local ids = form.minQualityIDs

    if type(ids) ~= "table" or #ids < 2 then

        return nil, "Quality data unavailable"

    end

    local qualityID = ids[#ids]

    if type(qualityID) ~= "number"
        or qualityID <= 0 then

        return nil, "Invalid quality data"

    end

    local transaction = form.transaction

    -- Read selected reagents, including Spark and Crests.

    local reagents = Safe(
        transaction.CreateOptionalCraftingReagentInfoTbl,
        transaction
    )

    if type(reagents) ~= "table" then

        return nil, "Reagent preview unavailable"

    end

    -- Handle recraft item allocation.

    local guid

    if form.order.isRecraft then

        guid = Safe(
            transaction.GetRecraftAllocation,
            transaction
        )

        if not guid or guid == "" then

            return nil, "Select the recraft item"

        end

    end

    -- Read output item information.

    local result = Safe(

        C_TradeSkillUI
            and C_TradeSkillUI.GetRecipeOutputItemData,

        entry.recipeID,

        reagents,

        guid,

        qualityID

    )

    if type(result) ~= "table"
        or type(result.hyperlink) ~= "string" then

        return nil, "Output item link unavailable"

    end

    local link = result.hyperlink

    local itemID = tonumber(
        link:match("item:(%d+)")
    )

    if not itemID then

        return nil, "Output item ID unavailable"

    end

    if entry.itemID and entry.itemID ~= itemID then

        return nil, "Output item does not match catalog"

    end

    -- Read actual item level.

    local level = Safe(

        C_Item
            and C_Item.GetDetailedItemLevelInfo,

        link

    )

    if type(level) ~= "number"
        or level <= 0
        or level % 1 ~= 0 then

        return nil, "Item level unavailable"

    end

    -- Never guess unsupported prices.

    if type(entry.prices[level]) ~= "number"
        or entry.prices[level] <= 0 then

        return nil,
            "Unsupported target item level: " .. level

    end

    return level, nil, link

end

-- ================================================================
-- PUBLIC ITEM LEVEL API
-- ================================================================

function NC.GetTargetItemLevel(entry, form)

    if not entry then

        return nil, "Recipe unavailable"

    end

    if NC.IsPvPRecipe(entry) then

        return nil, "Fixed PvP price"

    end

    if type(entry.prices) ~= "table" then

        return nil, "No tiered price"

    end

    local ok, level, reason, link = pcall(

        Resolve,

        entry,

        form or NC.GetCatalogForm()

    )

    if not ok then

        return nil, "Could not read Blizzard preview"

    end

    return level, reason, link

end

-- ================================================================
-- STANDARD PRICE
-- ================================================================

function NC.GetStandardPrice(entry, isRecraft)

    if type(entry) ~= "table" then
        return nil
    end

    -- ============================================================
    -- PVP FIXED PRICE
    -- ============================================================

    if NC.IsPvPRecipe(entry) then

        local price

        if isRecraft then

            price = tonumber(entry.recraftPrice)

        else

            price = tonumber(entry.craftPrice)

        end

        if price and price > 0 then
            return price
        end

        return nil

    end

    -- ============================================================
    -- PVE DYNAMIC PRICE
    -- ============================================================

    if type(entry.prices) == "table" then

        local level = NC.GetTargetItemLevel(entry)

        if not level then
            return nil
        end

        local price = tonumber(entry.prices[level])

        if price and price > 0 then
            return price
        end

        return nil

    end

    -- ============================================================
    -- LOCAL TEST RECIPES
    -- ============================================================

    local price

    if isRecraft then

        price = tonumber(entry.recraftPrice)

    else

        price = tonumber(entry.craftPrice)

    end

    if price and price > 0 then
        return price
    end

    return nil

end

-- ================================================================
-- DISCOUNTED PRICE
-- ================================================================

function NC.GetDiscountedPrice(entry, isRecraft)

    local standard = NC.GetStandardPrice(
        entry,
        isRecraft
    )

    if type(standard) ~= "number"
        or standard <= 0 then

        return nil

    end

    local discount = tonumber(NC.Config.Discount) or 50

    discount = math.max(
        0,
        math.min(100, discount)
    )

    -- Return price in copper.

    return math.floor(

        standard
        * 10000
        * (100 - discount)
        / 100

    )

end

-- ================================================================
-- REGISTERED CRAFTER CHARACTERS
-- ================================================================

function NC.GetCatalogContacts()

    local list = {}
    local seen = {}

    for _, entry in pairs(NC.Catalog) do

        if type(entry.crafter) == "string"
            and entry.crafter ~= "" then

            local key = entry.crafter
                :gsub("'", "")
                :gsub("%s+", "")
                :lower()

            if not seen[key] then

                seen[key] = true

                list[#list + 1] = entry.crafter

            end

        end

    end

    table.sort(list)

    return list

end

-- ================================================================
-- CATALOG COUNTS
-- ================================================================

function NC.GetCatalogCounts()

    local pve = 0
    local pvp = 0

    for _, entry in pairs(NC.Catalog) do

        if NC.IsPvPRecipe(entry) then

            pvp = pvp + 1

        else

            pve = pve + 1

        end

    end

    return pve, pvp

end

-- ================================================================
-- INDEPENDENT DIAGNOSTIC COMMAND
-- ================================================================

SLASH_NEWCRAFTCATALOGDEBUG1 = "/ncdebug"

SlashCmdList.NEWCRAFTCATALOGDEBUG = function()

    local pve, pvp = NC.GetCatalogCounts()

    Print(
        "Version: " ..
        NC.Config.Version
    )

    Print(
        "Configuration: " ..
        GREEN ..
        "OK" ..
        RESET
    )

    Print(
        "PvE recipes: " ..
        tostring(pve)
    )

    Print(
        "PvP recipes: " ..
        tostring(pvp)
    )

    Print(
        "Total recipes: " ..
        tostring(pve + pvp)
    )

    Print(
        "Crafter contacts: " ..
        tostring(#NC.GetCatalogContacts())
    )

    Print(
        "Core command: " ..
        type(SlashCmdList.NEWCRAFTORDERPLUS)
    )

end

-- ================================================================
-- STARTUP DIAGNOSTICS
-- ================================================================

local pveCount, pvpCount = NC.GetCatalogCounts()

-- NEWCRAFT CLEAN STARTUP

if pveCount == 0 then

    Print(
        RED ..
        "CatalogData.lua missing or empty." ..
        RESET
    )

else

    -- NEWCRAFT CLEAN STARTUP

end

if pvpCount == 0 then

    Print(
        RED ..
        "PvPData.lua missing or empty." ..
        RESET
    )

else

    -- NEWCRAFT CLEAN STARTUP

end