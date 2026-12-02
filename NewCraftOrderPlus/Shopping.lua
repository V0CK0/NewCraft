local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- SMART SHOPPING v0.7.0
-- ================================================================

NC.Shopping = {}

local S = NC.Shopping

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local GRAY = "|cFF999999"
local RESET = "|r"

local trackButton

-- ================================================================
-- HELPERS
-- ================================================================

local function Print(message)
    print(GOLD .. "[NewCraft+]" .. RESET .. " " .. tostring(message))
end

local function Safe(func, ...)
    if type(func) ~= "function" then
        return nil
    end

    local ok, result = pcall(func, ...)

    if not ok then
        return nil
    end

    if issecretvalue and issecretvalue(result) then
        return nil
    end

    return result
end

-- ================================================================
-- DATABASE
-- ================================================================

local function DB()

    if type(NewCraftOrderPlusDB) ~= "table" then
        NewCraftOrderPlusDB = {}
    end

    if type(NewCraftOrderPlusDB.shopping) ~= "table" then
        NewCraftOrderPlusDB.shopping = {}
    end

    return NewCraftOrderPlusDB.shopping

end

local function CharacterKey()

    return UnitGUID("player")
        or UnitName("player") .. "-" .. GetRealmName()

end

function S.GetTrackedRecipe()

    local data = DB()[CharacterKey()]

    if type(data) == "table"
        and type(data.materials) == "table" then

        return data

    end

end

-- ================================================================
-- CURRENT ORDER FORM
-- ================================================================

function S.GetCurrentForm()

    local root = _G.ProfessionsCustomerOrdersFrame
    local form = root and root.Form

    if not form
        or not form:IsVisible()
        or not form.order
        or form.committed
        or not form.transaction
        or not form.order.spellID then

        return nil

    end

    if form.order.isRecraft and not form.recraftGUID then
        return nil
    end

    return form

end

-- ================================================================
-- MONEY
-- ================================================================

function S.FormatGoldNumber(value)

    local text = tostring(
        math.floor(value)
    )

    return (
        text:reverse()
            :gsub("(%d%d%d)", "%1,")
            :reverse()
            :gsub("^,", "")
    )

end

function S.FormatMoney(copper)

    copper = math.max(
        0,
        math.floor(tonumber(copper) or 0)
    )

    local text = Safe(
        C_CurrencyInfo.GetCoinTextureString,
        copper
    )

    if type(text) == "string" then

        return (
            text:gsub(
                "^(%d+)",
                function(n)

                    return S.FormatGoldNumber(
                        tonumber(n)
                    )

                end,
                1
            )
        )

    end

    return string.format(

        "%s G %02d S %02d C",

        S.FormatGoldNumber(
            math.floor(copper / 10000)
        ),
        math.floor((copper % 10000) / 100),
        copper % 100
    )

end

-- ================================================================
-- QUALITY
-- ================================================================

function S.GetQualityInfo(itemID)

    if not itemID then
        return nil
    end

    return Safe(
        C_TradeSkillUI.GetItemReagentQualityInfo,
        itemID
    )

end

function S.GetReagentQuality(itemID)

    local info = S.GetQualityInfo(itemID)

    if type(info) == "table"
        and type(info.quality) == "number"
        and info.quality > 0 then

        return info.quality

    end

    local quality = Safe(
        C_TradeSkillUI.GetItemReagentQualityByItemInfo,
        itemID
    )

    if type(quality) == "number" and quality > 0 then
        return quality
    end

end

function S.GetQualityMarkup(material)

    local info = S.GetQualityInfo(material.itemID)

    if type(info) == "table" then

        local atlas =
            info.iconSmall
            or info.iconInventory
            or info.icon

        if atlas then

            local markup = Safe(
                CreateAtlasMarkup,
                atlas,
                13,
                13
            )

            if markup then
                return " " .. markup
            end

        end

    end

    if material.quality then
        return " [Q" .. material.quality .. "]"
    end

    return ""

end

-- ================================================================
-- ITEM INFORMATION
-- ================================================================

function S.GetItemInfo(itemID)

    local name, link, rarity, level, minLevel,
        itemType, itemSubType, stackCount,
        equipLoc, icon, sellPrice, classID,
        subclassID, bindType = C_Item.GetItemInfo(itemID)

    if not name then

        Safe(
            C_Item.RequestLoadItemDataByID,
            itemID
        )

    end

    return name, icon, bindType

end

-- ================================================================
-- NC_RC3_INVENTORY_SNAPSHOT
-- ================================================================

local inventorySnapshot

function S.WithInventorySnapshot(fn, ...)

    -- Nested refreshes share the current snapshot.

    if inventorySnapshot then

        return fn(...)

    end

    inventorySnapshot = {}

    local function Finish(ok, ...)

        -- Always release the snapshot,
        -- even when the refresh fails.

        inventorySnapshot = nil

        if not ok then

            error((...), 0)

        end

        return ...

    end

    return Finish(
        pcall(fn, ...)
    )

end

local function ItemCount(itemID)

    local cache = inventorySnapshot

    local cacheable =
        cache
        and type(itemID) == "number"
        and not (
            issecretvalue
            and issecretvalue(itemID)
        )
        and itemID > 0

    if cacheable
        and cache[itemID] ~= nil then

        return cache[itemID]

    end

    -- Preserve the original inventory restrictions.
    -- No bank, mail or account-wide stock.

    local count = Safe(
        C_Item.GetItemCount,
        itemID,
        false,
        false,
        false,
        false
    )

    -- Do not cache unknown results.

    if cacheable
        and type(count) == "number" then

        cache[itemID] = count

    end

    return count

end

local function CurrencyCount(currencyID)

    local info = Safe(
        C_CurrencyInfo.GetCurrencyInfo,
        currencyID
    )

    return info and info.quantity or nil

end

-- ================================================================
-- REAGENT CANDIDATES
-- ================================================================

local function Candidates(slot)

    local list = {}
    local seen = {}

    for _, reagent in ipairs(slot.reagents or {}) do

        local itemID = tonumber(reagent.itemID)
        local currencyID = tonumber(reagent.currencyID)

        local key
        local candidate

        if itemID and itemID > 0 then

            key = "item:" .. itemID
            candidate = {
                itemID = itemID
            }

        elseif currencyID and currencyID > 0 then

            key = "currency:" .. currencyID
            candidate = {
                currencyID = currencyID
            }

        end

        if key and not seen[key] then

            seen[key] = true
            list[#list + 1] = candidate

        end

    end

    return list

end

local function BestReagent(candidates)

    if #candidates == 0 then
        return nil
    end

    if #candidates == 1 then

        local c = candidates[1]

        return {
            itemID = c.itemID,
            currencyID = c.currencyID,
            quality = c.itemID
                and S.GetReagentQuality(c.itemID)
                or nil
        }

    end

    local best
    local tied = false

    for _, c in ipairs(candidates) do

        local quality = c.itemID
            and S.GetReagentQuality(c.itemID)

        -- Do not guess between unresolved alternatives.

        if not quality then
            return nil
        end

        if not best or quality > best.quality then

            best = {
                itemID = c.itemID,
                quality = quality
            }

            tied = false

        elseif quality == best.quality then

            tied = true

        end

    end

    if tied then
        return nil
    end

    return best

end

-- ================================================================
-- REAGENT NAME
-- ================================================================

local function SlotName(slot, candidates, index)

    if slot.slotInfo
        and type(slot.slotInfo.slotText) == "string"
        and slot.slotInfo.slotText ~= "" then

        return slot.slotInfo.slotText

    end

    local first = candidates[1]

    if first then

        if first.itemID then

            local name = S.GetItemInfo(first.itemID)

            if name then
                return name
            end

        elseif first.currencyID then

            local info = Safe(
                C_CurrencyInfo.GetCurrencyInfo,
                first.currencyID
            )

            if info and info.name then
                return info.name
            end

        end

    end

    return "Reagent slot " .. index

end

-- ================================================================
-- RECRAFT MODIFICATIONS
-- ================================================================

local function GetFirstReagent(transaction, index)

    local allocations = Safe(
        transaction.GetAllocations,
        transaction,
        index
    )

    if not allocations then
        return nil
    end

    local first = Safe(
        allocations.GetFirstAllocation,
        allocations
    )

    if first then

        return Safe(
            first.GetReagent,
            first
        )

    end

end

local function IsRetainedModification(form, slot, index)

    if not form.order.isRecraft then
        return false
    end

    if slot.reagentType ~= Enum.CraftingReagentType.Modifying then
        return false
    end

    local transaction = form.transaction

    local original = Safe(
        transaction.GetOriginalModification,
        transaction,
        slot.dataSlotIndex
    )

    local current = GetFirstReagent(
        transaction,
        index
    )

    if not original
        or not original.reagent
        or not current then

        return false

    end

    if not ProfessionsUtil then
        return false
    end

    return Safe(
        ProfessionsUtil.CraftingReagentMatches,
        original.reagent,
        current
    ) == true

end

-- ================================================================
-- SLOT PLAN
--
-- Shared by Shopping and Advanced Protection.
-- Reads the current transaction, not the normal craft schematic.
-- ================================================================

function S.GetSlotPlan(form)

    form = form or S.GetCurrentForm()

    if not form or not form.transaction then
        return nil
    end

    local transaction = form.transaction

    local schematic = Safe(
        transaction.GetRecipeSchematic,
        transaction
    )

    if type(schematic) ~= "table"
        or type(schematic.reagentSlotSchematics) ~= "table" then

        return nil

    end

    local plan = {}

    for index, slot in ipairs(schematic.reagentSlotSchematics) do

        local crafterOnly =
            slot.orderSource ==
            Enum.CraftingOrderReagentSource.Crafter

        local finishing =
            slot.reagentType ==
            Enum.CraftingReagentType.Finishing

        if slot.required
            and not crafterOnly
            and not finishing
            and not slot.hiddenInCraftingForm then

            local candidates = Candidates(slot)

            local basic =
                slot.reagentType ==
                Enum.CraftingReagentType.Basic

            local special =
                slot.reagentType ==
                Enum.CraftingReagentType.Modifying

            local variable = Safe(
                slot.HasVariableQuantities,
                slot
            ) == true

            if not variable and slot.IsVariableQuantityReagent then

                for _, reagent in ipairs(slot.reagents or {}) do

                    if Safe(
                        slot.IsVariableQuantityReagent,
                        slot,
                        reagent
                    ) == true then

                        variable = true
                        break

                    end

                end

            end

            local selected

            if basic and not variable then
                selected = BestReagent(candidates)
            end

            local required =
                tonumber(slot.quantityRequired) or 0

            local current = GetFirstReagent(
                transaction,
                index
            )

            if variable and current then

                required = Safe(
                    slot.GetQuantityRequired,
                    slot,
                    current
                ) or required

            end

            local allocated = Safe(
                transaction.AccumulateAllocations,
                transaction,
                index
            )

            local complete = Safe(
                transaction.HasAllAllocations,
                transaction,
                index
            )

            local retained = IsRetainedModification(
                form,
                slot,
                index
            )

            local name = SlotName(
                slot,
                candidates,
                index
            )

            if selected and selected.itemID then

                local itemName = S.GetItemInfo(
                    selected.itemID
                )

                name = itemName or name

            end

            local lowQuality = false
            local qualityUnknown = false

            -- Inspect the reagents actually allocated to this slot.

            if basic then

                local maxQuality =
                    selected and selected.quality

                if maxQuality then

                    local ok = pcall(function()

                        for _, allocation in transaction:EnumerateAllocations(index) do

                            local reagent = allocation:GetReagent()
                            local quantity = allocation:GetQuantity()

                            if quantity > 0 and reagent.itemID then

                                local quality = S.GetReagentQuality(
                                    reagent.itemID
                                )

                                if not quality then

                                    qualityUnknown = true

                                elseif quality < maxQuality then

                                    lowQuality = true

                                end

                            end

                        end

                    end)

                    if not ok then
                        qualityUnknown = true
                    end

                elseif #candidates > 1
                    and Professions
                    and Professions.ReagentInputMode then

                    local mode = Safe(
                        Professions.GetReagentInputMode,
                        slot
                    )

                    if mode == Professions.ReagentInputMode.Quality then
                        qualityUnknown = true
                    end

                end

            end

            plan[#plan + 1] = {
                index = index,
                name = name,
                required = required,
                allocated = allocated,
                complete = complete,
                retained = retained,
                basic = basic,
                special = special,
                variable = variable,
                candidates = candidates,
                selected = selected,
                lowQuality = lowQuality,
                qualityUnknown = qualityUnknown
            }

        end

    end

    return plan, schematic

end

-- ================================================================
-- SPECIAL REAGENT INVENTORY
-- ================================================================

local function SpecialCount(material)

    if material.variableQuantity then
        return nil
    end

    local reagents = material.reagents

    if type(reagents) ~= "table" or #reagents == 0 then
        return nil
    end

    if ProfessionsUtil then

        local count = Safe(
            ProfessionsUtil.AccumulateReagentsInPossession,
            reagents
        )

        if type(count) == "number" then
            return count
        end

    end

    local total = 0

    for _, reagent in ipairs(reagents) do

        local count

        if reagent.itemID then

            count = ItemCount(reagent.itemID)

        elseif reagent.currencyID then

            count = CurrencyCount(reagent.currencyID)

        end

        if type(count) ~= "number" then
            return nil
        end

        total = total + count

    end

    return total

end

function S.GetOwned(material)

    if material.manual then

        if material.special then
            return SpecialCount(material)
        end

        return nil

    end

    if material.itemID then
        return ItemCount(material.itemID)
    end

    if material.currencyID then
        return CurrencyCount(material.currencyID)
    end

end

function S.GetMissing(material)

    local owned = S.GetOwned(material)

    if type(owned) ~= "number"
        or type(material.required) ~= "number" then

        return nil

    end

    return math.max(
        0,
        material.required - owned
    )

end

-- ================================================================
-- AUCTION AVAILABILITY
-- ================================================================

function S.CanSearch(material)

    if material.manual then
        return false, "Manual reagent"
    end

    if material.currencyID then
        return false, "Currency"
    end

    if not material.itemID then
        return false, "Unknown item"
    end

    local name, icon, bindType =
        S.GetItemInfo(material.itemID)

    if not name or bindType == nil then
        return false, "Loading..."
    end

    if bindType == 1 then
        return false, "Bind on Pickup"
    end

    return true

end

-- ================================================================
-- BUILD SHOPPING LIST
-- ================================================================

local function BuildMaterials(plan)

    local list = {}
    local indexed = {}

    for _, slot in ipairs(plan) do

        -- Existing recraft modifications do not need to be bought again.

        if not slot.retained then

            local selected = slot.selected

            if selected and slot.required > 0 then

                local key

                if selected.itemID then

                    key = "item:" .. selected.itemID

                else

                    key = "currency:" .. selected.currencyID

                end

                if indexed[key] then

                    indexed[key].required =
                        indexed[key].required + slot.required

                else

                    local material = {
                        itemID = selected.itemID,
                        currencyID = selected.currencyID,
                        quality = selected.quality,
                        required = slot.required
                    }

                    list[#list + 1] = material
                    indexed[key] = material

                end

            else

                list[#list + 1] = {
                    name = slot.name,
                    required = slot.required,
                    manual = true,
                    special = slot.special,
                    variableQuantity =
                        slot.variable or slot.required <= 0,
                    reagents = slot.candidates
                }

            end

        end

    end

    return list

end

-- ================================================================
-- MATCH TRACKED RECIPE
-- ================================================================

function S.MatchesForm(recipe, form)

    if not recipe or not form or not form.order then
        return false
    end

    if recipe.recipeID ~= tonumber(form.order.spellID) then
        return false
    end

    local recraft = form.order.isRecraft == true

    if (recipe.isRecraft == true) ~= recraft then
        return false
    end

    if recraft then
        return recipe.recraftGUID == form.recraftGUID
    end

    return true

end

-- ================================================================
-- CLEAR AND UNTRACK
-- ================================================================

function S.IsShoppingTracked(form)
    local recipe = S.GetTrackedRecipe()

    if not S.MatchesForm(recipe, form) then
        return false
    end

    local checkbox = form.TrackRecipeCheckbox
        and form.TrackRecipeCheckbox.Checkbox

    if checkbox then
        local checked = Safe(checkbox.GetChecked, checkbox)

        if checked ~= nil then
            return checked == true
        end
    end

    return true
end

function S.Clear(quiet)

    local recipe = S.GetTrackedRecipe()

    if recipe and recipe.recipeID then

        Safe(
            C_TradeSkillUI.SetRecipeTracked,
            recipe.recipeID,
            false,
            recipe.isRecraft == true
        )

    end

    DB()[CharacterKey()] = nil

    if quiet ~= true then
        Print("Shopping list cleared and recipe untracked.")
    end

    if NC.AuctionHouse then
        NC.AuctionHouse.Refresh()
    end

end

-- ================================================================
-- TRACK CURRENT CRAFT OR RECRAFT
-- ================================================================

function S.TrackCurrentRecipe()

    local form = S.GetCurrentForm()

    if not form or form.pendingOrderPlacement then

        Print("Open a supported Crafting Order first.")
        return

    end

    local recipeID = tonumber(form.order.spellID)
    local recraft = form.order.isRecraft == true

    local entry = NC.GetCatalogEntry(recipeID)

    if not entry then

        Print("This recipe is not supported.")
        return

    end

    local ok, plan, schematic = pcall(
        S.GetSlotPlan,
        form
    )

    if not ok or type(plan) ~= "table" then

        Print(RED .. "Could not read recipe materials." .. RESET)
        return

    end

    local materials = BuildMaterials(plan)

    local previous = S.GetTrackedRecipe()

    if previous and (
        previous.recipeID ~= recipeID
        or (previous.isRecraft == true) ~= recraft
    ) then

        Safe(
            C_TradeSkillUI.SetRecipeTracked,
            previous.recipeID,
            false,
            previous.isRecraft == true
        )

    end

    local trackingOK = pcall(
        C_TradeSkillUI.SetRecipeTracked,
        recipeID,
        true,
        recraft
    )

    if not trackingOK then
        Print("Blizzard recipe tracking unavailable.")
    end

    local name =
        schematic.name
        or entry.name
        or ("Recipe " .. recipeID)

    local commission = NC.GetDiscountedPrice(
        entry,
        recraft
    )

    local standard = NC.GetStandardPrice(
        entry,
        recraft
    )

    if recraft then
        name = name .. " (Recraft)"
    end

    DB()[CharacterKey()] = {
        schemaVersion = 3,

        outputItemID =
            tonumber(form.order.itemID)
            or tonumber(schematic.outputItemID),

        icon =
            Safe(
                C_Item and C_Item.GetItemIconByID,
                tonumber(form.order.itemID)
                    or tonumber(schematic.outputItemID)
            )
            or schematic.icon,
        recipeID = recipeID,
        skillLineAbilityID = form.order.skillLineAbilityID,
        name = name,
        materials = materials,
        isRecraft = recraft,
        recraftGUID = recraft and form.recraftGUID or nil,
        commission = commission,
        standardPrice = standard
            and math.floor(standard * 10000)
            or nil,
        postingFee = tonumber(form.depositCost),
        duration = form.duration,
        completed = false
    }

    for _, material in ipairs(materials) do

        if material.itemID then
            S.GetItemInfo(material.itemID)
        end

        for _, reagent in ipairs(material.reagents or {}) do

            if reagent.itemID then
                S.GetItemInfo(reagent.itemID)
            end

        end

    end

    if #materials == 0 then

        Print(
            GREEN ..
            "No additional required materials." ..
            RESET
        )

    else

        Print(
            GREEN ..
            (recraft and "Recraft shopping list ready."
                or "Shopping list ready.") ..
            RESET ..
            " Open the Auction House."
        )

    end

    if NC.AuctionHouse then
        NC.AuctionHouse.Refresh()
    end

end

-- ================================================================
-- MATERIAL DISPLAY
-- ================================================================

function S.GetMaterialDisplay(material)

    local name = material.name
    local icon

    if material.itemID then

        local n, i = S.GetItemInfo(material.itemID)

        name = n or name
        icon = i

    elseif material.currencyID then

        local info = Safe(
            C_CurrencyInfo.GetCurrencyInfo,
            material.currencyID
        )

        if info then

            name = info.name or name
            icon = info.iconFileID

        end

    elseif material.reagents and material.reagents[1] then

        local reagent = material.reagents[1]

        if reagent.itemID then

            local n, i = S.GetItemInfo(reagent.itemID)

            name = name or n
            icon = i

        elseif reagent.currencyID then

            local info = Safe(
                C_CurrencyInfo.GetCurrencyInfo,
                reagent.currencyID
            )

            if info then

                name = name or info.name
                icon = info.iconFileID

            end

        end

    end

    return name or "Loading material...",
        icon or 134400

end

-- ================================================================
-- CREATE TRACK BUTTON
-- ================================================================

local function CreateTrackButton(panel)

    if trackButton then
        return
    end

    trackButton = CreateFrame(
        "Button",
        "NewCraftShoppingTrackButton",
        panel,
        "BackdropTemplate"
    )

    trackButton:SetSize(
        panel:GetWidth(),
        34
    )

    trackButton:SetPoint(
        "TOP",
        panel,
        "BOTTOM",
        0,
        -6
    )

    trackButton:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1
    })

    trackButton:SetBackdropColor(
        0.94, 0.77, 0.06, 1
    )

    trackButton:SetBackdropBorderColor(
        0.94, 0.77, 0.06, 1
    )

    trackButton.Text = trackButton:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )

    trackButton.Text:SetPoint("CENTER")
    trackButton.Text:SetTextColor(0.05, 0.05, 0.05)
    trackButton.Text:SetText("Track Materials")

    trackButton:SetScript(
        "OnClick",
        S.TrackCurrentRecipe
    )

    trackButton:SetScript("OnEnter", function(self)

        GameTooltip:SetOwner(
            self,
            "ANCHOR_RIGHT"
        )

        GameTooltip:SetText(
            "NewCraft+ Smart Shopping"
        )

        GameTooltip:AddLine(
            "Track required materials for this craft or recraft.",
            1, 1, 1, true
        )

        GameTooltip:AddLine(
            "Maximum quality materials are prioritized.",
            1, 0.77, 0.06, true
        )

        GameTooltip:AddLine(
            "Optional reagents must be checked separately.",
            0.7, 0.7, 0.7, true
        )

        GameTooltip:Show()

    end)

    trackButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

end

-- ================================================================
-- UPDATE TRACK BUTTON
-- ================================================================

local function UpdateTrackButton()

    local panel = _G.NewCraftOrderPlusPanel

    if not panel then
        return
    end

    CreateTrackButton(panel)

    local form = S.GetCurrentForm()

    if not panel:IsVisible()
        or not form
        or not NC.GetCatalogEntry(form.order.spellID) then

        trackButton:Hide()
        return

    end

    local tracked = S.IsShoppingTracked(form)

    if tracked then

        trackButton.Text:SetText(
            "Refresh Shopping List"
        )

        trackButton:SetBackdropColor(
            0.33, 0.87, 0.53, 1
        )

    else

        trackButton.Text:SetText(
            "Track Materials"
        )

        trackButton:SetBackdropColor(
            0.94, 0.77, 0.06, 1
        )

    end

    trackButton:SetEnabled(
        not form.pendingOrderPlacement
    )

    if NC.OrderJourneyHideTrack
        and NC.OrderJourneyHideTrack(form) then

        trackButton:Hide()

    else

        trackButton:Show()

    end

end

-- ================================================================
-- EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:SetScript("OnEvent", function()

    C_Timer.NewTicker(
        0.5,
        UpdateTrackButton
    )

end)

-- ================================================================
-- SLASH COMMANDS
-- ================================================================

SLASH_NEWCRAFTSHOPPING1 = "/ncshop"

SlashCmdList.NEWCRAFTSHOPPING = function(message)

    message = (message or ""):lower()

    if message == "clear" then

        S.Clear()

    elseif message == "track" then

        S.TrackCurrentRecipe()

    elseif message == "search" then

        if NC.AuctionHouse then
            NC.AuctionHouse.SearchAll()
        end

    else

        Print("/ncshop track - Track current recipe")
        Print("/ncshop clear - Clear and untrack recipe")
        Print("/ncshop search - Search missing materials")

    end

end