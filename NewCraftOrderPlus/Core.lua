local ADDON_NAME, NC = ...

-- NewCraft+ - Core v0.9.3

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local ORANGE = "|cFFFFB74D"
local GRAY = "|cFF999999"
local WHITE = "|cFFFFFFFF"
local RESET = "|r"

local COLORS = {
    gold = {241/255, 196/255, 15/255},
    green = {0.33, 0.87, 0.53},
    red = {1, 0.40, 0.40},
    gray = {0.60, 0.60, 0.60}
}

local panel, installed
local RefreshPanel

-- CHAT AND DATABASE

local function Print(message)
    print(GOLD .. "[NewCraft+] " .. RESET .. tostring(message))
end

local function InitializeDatabase()
    if type(NewCraftOrderPlusDB) ~= "table" then
        NewCraftOrderPlusDB = {}
    end

    if type(NewCraftOrderPlusDB.testCatalog) ~= "table" then
        NewCraftOrderPlusDB.testCatalog = {}
    end
end

local function FormatGold(copper)
    copper = math.floor(tonumber(copper) or 0)

    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)

    local text = tostring(gold)
        :reverse()
        :gsub("(%d%d%d)", "%1 ")
        :reverse()
        :gsub("^ ", "")

    if silver > 0 then
        text = text .. string.format(".%02d", silver)
    end

    return text .. " G"
end

-- SAFE API

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end

    local ok, result = pcall(fn, ...)

    if not ok or (issecretvalue and issecretvalue(result)) then
        return nil
    end

    return result
end

local function SafeCall(object, method, ...)
    if not object then return nil end
    return Safe(object[method], object, ...)
end

-- BLIZZARD CRAFTING ORDERS

local function GetOrderForm()
    local root = _G.ProfessionsCustomerOrdersFrame
    return root and root.Form
end

local function GetCurrentOrder()
    local form = GetOrderForm()

    if not form
        or not form:IsVisible()
        or not form.order
        or form.committed then
        return nil
    end

    local id = tonumber(form.order.spellID)

    if not id or id <= 0 then
        return nil
    end

    return form, id, form.order.isRecraft == true
end

local function GetRecipeSchematic(form)
    return SafeCall(form.transaction, "GetRecipeSchematic")
end

local function GetRecipeName(form, id)
    local schematic = GetRecipeSchematic(form)

    return schematic and schematic.name
        or ("Recipe " .. id)
end

local function GetProfessionName(form, entry)
    if entry and entry.profession then
        return entry.profession
    end

    return Safe(
        C_TradeSkillUI
            and C_TradeSkillUI.GetProfessionNameForSkillLineAbility,
        form.order.skillLineAbilityID
    ) or "Crafting"
end

local function GetItemIcon(form, id)
    local iconFn = C_Item and C_Item.GetItemIconByID

    local icon = Safe(iconFn, tonumber(form.order.itemID))

    if icon then return icon end

    local schematic = GetRecipeSchematic(form)

    if schematic and schematic.outputItemID then
        icon = Safe(iconFn, schematic.outputItemID)

        if icon then return icon end
    end

    local info = Safe(
        C_TradeSkillUI
            and C_TradeSkillUI.GetRecipeOutputItemData,
        id
    )

    if type(info) == "table" then
        return info.icon
            or Safe(iconFn, info.itemID)
            or 134400
    end

    return 134400
end

-- ORDER PROTECTION

local function NormalizeName(name)
    if type(name) ~= "string" then
        return ""
    end

    return name
        :gsub("%s+", "")
        :gsub("'", "")
        :lower()
end

local function CheckCrafter(form, entry)
    local personal =
        form.order.orderType == Enum.CraftingOrderType.Personal

    local recipient = SafeCall(form.OrderRecipientTarget, "GetText")
    local selected = NormalizeName(recipient)

    if not personal then
        return false, "Select Personal Order"
    end

    if selected == "" then
        return false, "Crafter not selected"
    end

    if selected == NormalizeName(entry.crafter) then
        return true, "Correct crafter"
    end

    return false, "Incorrect crafter"
end

-- SMART TIPS

local function GetCommission(form)
    local input =
        form.PaymentContainer
        and form.PaymentContainer.TipMoneyInputFrame

    local amount = SafeCall(input, "GetAmount")

    if type(amount) == "number"
        and amount >= 0
        and amount < math.huge then
        return amount
    end
end

-- ================================================================
-- INLINE COMMISSION PROTECTION 141
-- ================================================================

local function CommissionNumber(value)

    if type(issecretvalue) == "function"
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

function NC.FormatCommissionDifference(copper)

    copper =
        math.floor(
            CommissionNumber(copper) or 0
        )

    local gold =
        math.floor(copper / 10000)

    local silver =
        math.floor(
            copper % 10000 / 100
        )

    local rest =
        copper % 100

    local formatted =
        tostring(gold)
            :reverse()
            :gsub("(%d%d%d)", "%1,")
            :reverse()
            :gsub("^,", "")

    local parts = {}

    if gold > 0 then

        parts[#parts + 1] =
            formatted .. " g"

    end

    if silver > 0 then

        parts[#parts + 1] =
            silver .. " s"

    end

    if rest > 0 then

        parts[#parts + 1] =
            rest .. " c"

    end

    if #parts == 0 then

        return "0 g"

    end

    return table.concat(parts, " ")

end

function NC.GetCommissionProtectionState(form, expected)

    expected =
        CommissionNumber(expected)

    local input =

        form

        and form.PaymentContainer

        and form.PaymentContainer.TipMoneyInputFrame

    local actual

    if input
        and type(input.GetAmount) == "function" then

        local ok, amount =
            pcall(
                input.GetAmount,
                input
            )

        if ok then

            actual =
                CommissionNumber(amount)

        end

    end

    local result = {

        expected = expected,

        actual = actual,

        valid = false,

        difference = nil,

        status = "UNVERIFIED"

    }

    -- Never compare an estimated price.

    if expected == nil then

        return result

    end

    if actual == nil then

        result.status = "UNKNOWN"

        return result

    end

    local difference =
        actual - expected

    result.difference =
        math.abs(difference)

    if difference < 0 then

        result.status = "LOW"

    elseif difference > 0 then

        result.status = "EXTRA"

        result.valid = true

    else

        result.status = "CORRECT"

        result.valid = true

    end

    return result

end

local function CheckCommission(form, expected)

    local state =

        NC.GetCommissionProtectionState(

            form,

            expected

        )

    if state.status == "UNVERIFIED" then

        return nil,
            "Commission not verified"

    elseif state.status == "UNKNOWN" then

        return nil,
            "Commission not checked"

    elseif state.status == "LOW" then

        return false,

            "Commission too low (-" ..

            NC.FormatCommissionDifference(
                state.difference
            ) ..

            ")"

    elseif state.status == "EXTRA" then

        local recipeID =
            form.order
            and tonumber(form.order.spellID)

        local entry, isTest

        if recipeID then

            entry, isTest =
                NC.GetCatalogEntry(recipeID)

        end

        local correctCrafter =
            entry
            and not isTest
            and CheckCrafter(form, entry)

        if correctCrafter then

            return true,

                "Commission +" ..

                NC.FormatCommissionDifference(
                    state.difference
                ) ..

                " tip"

        end

        return true,
            "Commission above price"

    end

    return true,
        "Correct commission"

end

local function CheckMaterials(form)
    local schematic = GetRecipeSchematic(form)

    if not form.transaction
        or not schematic
        or type(schematic.reagentSlotSchematics) ~= "table"
        or not form.transaction.HasAllAllocations then

        return nil, "Materials not checked"
    end

    local ok, missing = pcall(function()
        local count = 0

        for index, slot in ipairs(schematic.reagentSlotSchematics) do
            if slot.required
                and slot.orderSource ~=
                    Enum.CraftingOrderReagentSource.Crafter then

                if not form.transaction:HasAllAllocations(index) then
                    count = count + 1
                end
            end
        end

        return count
    end)

    if not ok then
        return nil, "Materials not checked"
    end

    if missing > 0 then
        return false, "Missing materials (" .. missing .. " slots)"
    end

    if SafeCall(form.transaction, "HasMissingDependentReagents") then
        return false, "Missing dependent reagents"
    end

    return true, "Required materials provided"
end

-- REAGENT QUALITY

local function GetReagentItemID(data)
    if type(data) ~= "table" then return nil end

    if data.itemID then
        return tonumber(data.itemID)
    end

    if type(data.reagent) == "table" then
        return tonumber(data.reagent.itemID)
    end
end

local reagentQualityCache = {}

local function GetReagentQuality(itemID)
    itemID = tonumber(itemID)

    if not itemID or itemID <= 0 or not C_TradeSkillUI then
        return nil
    end

    if reagentQualityCache[itemID] then
        return reagentQualityCache[itemID]
    end

    local info = Safe(
        C_TradeSkillUI.GetItemReagentQualityInfo,
        itemID
    )

    local quality =
        type(info) == "table"
        and tonumber(info.quality)
        or nil

    if not quality or quality <= 0 then
        quality = Safe(
            C_TradeSkillUI.GetItemReagentQualityByItemInfo,
            itemID
        )
    end

    if type(quality) == "number" and quality > 0 then
        reagentQualityCache[itemID] = quality
        return quality
    end
end

local function CheckMaterialQuality(form, materialsOK)
    local tx = form.transaction
    local schematic = GetRecipeSchematic(form)

    if not tx
        or not schematic
        or type(schematic.reagentSlotSchematics) ~= "table" then
        return nil, "Reagent quality not checked"
    end

    local allocations = SafeCall(tx, "CreateCraftingReagentInfoTbl")

    if type(allocations) ~= "table" then
        return nil, "Reagent quality not checked"
    end

    local ok, low, checked, unknown = pcall(function()
        local maximumBySlot = {}
        local lowCount, verified, unresolved = 0, 0, 0

        for _, slot in ipairs(schematic.reagentSlotSchematics) do
            local maximum

            for _, reagent in ipairs(slot.reagents or {}) do
                local quality = GetReagentQuality(
                    GetReagentItemID(reagent)
                )

                if quality then
                    maximum = math.max(maximum or 0, quality)
                end
            end

            if slot.dataSlotIndex and maximum then
                maximumBySlot[slot.dataSlotIndex] = maximum
            end
        end

        for _, allocation in ipairs(allocations) do
            if (tonumber(allocation.quantity) or 0) > 0 then
                local id = GetReagentItemID(allocation)
                local quality = GetReagentQuality(id)
                local maximum = maximumBySlot[allocation.dataSlotIndex]

                if quality and maximum then
                    verified = verified + 1

                    if quality < maximum then
                        lowCount = lowCount + 1
                    end
                elseif quality or maximum or not id then
                    unresolved = unresolved + 1
                end
            end
        end

        return lowCount, verified, unresolved
    end)

    if not ok then
        return nil, "Reagent quality not checked"
    end

    if low > 0 then
        return false, "Low quality reagents (" .. low .. ")"
    end

    if materialsOK ~= true then
        return nil, "Reagent quality: incomplete"
    end

    if unknown > 0 then
        return nil, "Reagent quality: uncertain"
    end

    if checked > 0 then
        return true, "Maximum reagent quality"
    end

    return nil, "No ranked reagents detected"
end

-- MINIMUM QUALITY

local function CheckMinimumQuality(form, entry)
    if not form.transaction then
        return nil, "Minimum quality not checked"
    end

    local ids = form.minQualityIDs

    if type(ids) ~= "table" or #ids == 0 then
        return nil, "No minimum quality options"
    end

    if form.order.orderType ~= Enum.CraftingOrderType.Personal then
        return nil, "Select Personal Order first"
    end

    local rule = NC.GetMinimumQualityRule(entry)

    local expected =
        rule == "max" and #ids
        or rule == "none" and 1
        or tonumber(rule)

    if not expected
        or expected < 1
        or expected > #ids
        or expected % 1 ~= 0 then
        return nil, "Invalid quality configuration"
    end

    local selected = tonumber(form.order.minQuality) or 1

    if selected == expected then
        return true,
            rule == "none"
            and "Correct quality: None"
            or "Correct minimum quality"
    end

    if rule == "none" then
        return false, "Set minimum quality to None"
    end

    if rule == "max" then
        return false, "Select maximum quality"
    end

    return false, "Check minimum quality"
end

-- SMART SPARK AND HERALDRY DETECTION

local function SpecialKind(name)
    if type(name) ~= "string" then return nil end

    name = name:lower()

    if name:find("spark", 1, true) then
        return "spark"
    end

    if name:find("heraldry", 1, true) then
        return "heraldry"
    end
end

function NC.GetMissingSpecialReagents(form)
    local result = {}
    local S = NC.Shopping

    if not S or type(S.GetSlotPlan) ~= "function" then
        return result
    end

    local plan = Safe(S.GetSlotPlan, form)

    if type(plan) ~= "table" then
        return result
    end

    for _, slot in ipairs(plan) do
        if not slot.retained and slot.complete == false then
            local kind = SpecialKind(slot.name)

            if not kind then
                for _, candidate in ipairs(slot.candidates or {}) do
                    if candidate.itemID then
                        kind = SpecialKind(
                            Safe(S.GetItemInfo, candidate.itemID)
                        )

                        if kind then break end
                    end
                end
            end

            if kind then
                result[kind] = true
            end
        end
    end

    return result
end

-- SMART PRICE DETECTION

function NC.GetRecipePriceState(form, entry)
    local state = {
        verified = false,
        pvp = NC.IsPvPRecipe(entry)
    }

    if not form or not entry then return state end

    local recraft = form.order.isRecraft == true

    if type(entry.prices) == "table" and not state.pvp then
        state.level, state.reason, state.link =
            NC.GetTargetItemLevel(entry, form)

        if state.level then
            state.standard = entry.prices[state.level]
        end

        for _, value in pairs(entry.prices) do
            if type(value) == "number" and value > 0 then
                state.preview = math.min(state.preview or value, value)
            end
        end
    else
        state.standard = NC.GetStandardPrice(entry, recraft)
    end

    local discount = math.max(
        0,
        math.min(100, tonumber(NC.Config.Discount) or 50)
    )

    if type(state.standard) == "number" and state.standard > 0 then
        state.commission = math.floor(
            state.standard * 10000 * (100 - discount) / 100
        )

        state.verified = true

    elseif state.preview then
        state.previewCommission = math.floor(
            state.preview * 10000 * (100 - discount) / 100
        )
    end

    return state
end

-- UI HELPERS

local function CreateText(parent, font, x, y, text)
    local label = parent:CreateFontString(
        nil, "OVERLAY", font or "GameFontNormal"
    )

    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetText(text or "")
    label:SetJustifyH("LEFT")

    return label
end

local function CreateBackground(parent, x, y, w, h, r, g, b)
    local t = parent:CreateTexture(nil, "BACKGROUND")

    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetSize(w, h)
    t:SetColorTexture(r, g, b, 1)

    return t
end

local function CreateSeparator(parent, y)
    local t = parent:CreateTexture(nil, "ARTWORK")

    t:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)
    t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, y)
    t:SetHeight(1)
    t:SetColorTexture(0.40, 0.33, 0.10, 1)

    return t
end

local function CreateStatusRow(parent, y)
    local row = CreateFrame("Frame", nil, parent)

    row:SetSize(292, 18)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)

    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(13, 13)
    row.Icon:SetPoint("LEFT", row, "LEFT", 0, 0)

    row.Text = row:CreateFontString(
        nil, "OVERLAY", "GameFontHighlightSmall"
    )

    row.Text:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    row.Text:SetWidth(270)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)

    return row
end

local function SetStatusRow(row, status, message)
    local color, texture

    if status == true then
        color = COLORS.green
        texture = "ReadyCheck-Ready"
    elseif status == false then
        color = COLORS.red
        texture = "ReadyCheck-NotReady"
    else
        color = COLORS.gray
        texture = "ReadyCheck-Waiting"
    end

    row.Icon:SetTexture("Interface\\RaidFrame\\" .. texture)
    -- Optional tips are valid, not errors.

    local extraTip =

        type(message) == "string"

        and message:find(
            "^Commission %+.+" ..
            " tip$"
        ) ~= nil

    if extraTip then

        color = {
            1,
            215 / 255,
            0
        }

        row.Icon:SetTexture(

            "Interface\\AddOns\\NewCraftOrderPlus\\Media\\TipHeart.tga"

        )

    end

    row.Text:SetText(tostring(message or ""))
    row.Text:SetTextColor(color[1], color[2], color[3])
end

-- PREPARE PERSONAL ORDER

local function ApplyPersonalOrder()
    local form, recipeID, recraft = GetCurrentOrder()

    if not form then
        Print("No crafting order selected.")
        return
    end

    if form.pendingOrderPlacement
        or InCombatLockdown() then

        Print("Please wait for the current order.")
        return
    end

    local entry, isTest = NC.GetCatalogEntry(recipeID)

    if not entry then
        Print("This recipe is not supported.")
        return
    end

    -- NC_RC3_VERIFIED_PREPARE

    local priceState = Safe(
        NC.GetRecipePriceState,
        form,
        entry
    )

    local price =
        type(priceState) == "table"

        and priceState.verified == true

        and CommissionNumber(
            priceState.commission
        )

    if not price or price <= 0 then
        Print(
            ORANGE ..
            "Select required reagents to confirm your price." ..
            RESET
        )
        return
    end

    if type(entry.crafter) ~= "string" or entry.crafter == "" then
        Print("No crafter configured.")
        return
    end

    local recipient = form.OrderRecipientTarget

    local money =
        form.PaymentContainer
        and form.PaymentContainer.TipMoneyInputFrame

    if not form.SetOrderRecipient
        or not recipient
        or not recipient.SetText
        or not money
        or not money.SetAmount then

        Print(RED .. "Unsupported Blizzard interface." .. RESET)
        return
    end

    -- Preserve a voluntary tip only for the
    -- same verified recipient.

    local amountToApply = price

    if CheckCrafter(form, entry) then

        local state =
            NC.GetCommissionProtectionState(
                form,
                price
            )

        -- Never overwrite an unreadable commission.

        if state.actual == nil then

            Print(
                "Commission is not readable. Review the order first."
            )

            return

        end

        -- Preserve existing voluntary tips.

        if state.status == "EXTRA" then

            amountToApply =
                state.actual

        end

    end

    local ok, err = pcall(function()
        form:SetOrderRecipient(Enum.CraftingOrderType.Personal)

        recipient:SetText(entry.crafter)
        recipient:ClearFocus()

        if recipient.SetCursorPosition then
            recipient:SetCursorPosition(0)
        end

        money:SetAmount(amountToApply)

        local dropdown = form.OrderRecipientDropdown

        if dropdown and dropdown.GenerateMenu then
            dropdown:GenerateMenu()
        end

        if form.UpdateTotalPrice then
            form:UpdateTotalPrice()
        end

        if form.UpdateListOrderButton then
            form:UpdateListOrderButton()
        end
    end)

    if not ok then
        Print(RED .. "Could not prepare Personal Order." .. RESET)
        Print(err)
        return
    end

    if isTest then
        Print(
            ORANGE ..
            "TEST ENTRY - verify recipient and price!" ..
            RESET
        )
    end

    if CheckCrafter(form, entry) and CheckCommission(form, price) then
        Print(GREEN .. "Personal Order prepared." .. RESET)
        Print("Crafter: " .. WHITE .. entry.crafter .. RESET)
        local appliedCommission = GetCommission(form)

        if appliedCommission ~= nil then

            Print(
                "Commission: " ..
                GOLD ..
                FormatGold(appliedCommission) ..
                RESET
            )

        else

            Print("Commission: Unverified")

        end
    else
        Print(ORANGE .. "Please verify the prepared order." .. RESET)
    end

    if RefreshPanel then RefreshPanel() end

    -- Never submit orders automatically.
end

-- PANEL DESIGN

local function Backdrop(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1
    })
end

local function RightText(parent, font, y)
    local t = parent:CreateFontString(nil, "OVERLAY", font)

    t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -23, y)

    return t
end

local function CreatePanel(form)
    if panel then return panel end

    panel = CreateFrame(
        "Frame",
        "NewCraftOrderPlusPanel",
        form,
        "BackdropTemplate"
    )

    panel:SetSize(320, 442)
    panel:SetPoint("TOPLEFT", form, "TOPRIGHT", 12, 0)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)

    Backdrop(panel)

    -- NC_THICK_PANEL_BORDER
    local panelBackdrop = panel:GetBackdrop()

    if panelBackdrop then
        panelBackdrop.edgeSize = 2
        panel:SetBackdrop(panelBackdrop)
    end

    panel:SetBackdropColor(0.045, 0.045, 0.055, 0.98)
    panel:SetBackdropBorderColor(241/255, 196/255, 15/255, 1)

    -- HEADER

    panel.Logo = panel:CreateTexture(nil, "ARTWORK")
    panel.Logo:SetSize(32, 32)
    panel.Logo:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -14)
    panel.Logo:SetTexture(136241)

    panel.Title = CreateText(
        panel, "GameFontNormalLarge", 56, -14,
        GOLD .. "NewCraft+" .. RESET
    )

    panel.Slogan = CreateText(
        panel, "GameFontHighlightSmall", 56, -36,
        GRAY .. NC.Config.Slogan .. RESET
    )

    CreateSeparator(panel, -58)

    -- ITEM

    panel.ItemIcon = panel:CreateTexture(nil, "ARTWORK")
    panel.ItemIcon:SetSize(40, 40)
    panel.ItemIcon:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -70)
    panel.ItemIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    panel.ItemIcon:SetTexture(134400)

    panel.ItemName = CreateText(panel, "GameFontNormal", 64, -72, "")
    panel.ItemName:SetWidth(242)
    panel.ItemName:SetWordWrap(false)

    panel.ItemDescription = CreateText(
        panel, "GameFontHighlightSmall", 64, -94, ""
    )

    panel.ItemDescription:SetWidth(242)
    panel.ItemDescription:SetWordWrap(false)

    -- CRAFTER

    CreateBackground(panel, 14, -121, 292, 51, 0.10, 0.10, 0.12)

    panel.CrafterLabel = CreateText(
        panel, "GameFontHighlightSmall", 23, -129,
        GRAY .. "YOUR CRAFTER" .. RESET
    )

    panel.CrafterName = CreateText(
        panel, "GameFontNormal", 23, -147, ""
    )

    panel.CrafterName:SetWidth(195)
    panel.CrafterName:SetWordWrap(false)

    panel.CrafterStatus = RightText(
        panel, "GameFontHighlightSmall", -149
    )

    panel.CrafterStatus:SetText(GRAY .. "UNKNOWN" .. RESET)

    -- PRICE CARD

    CreateBackground(panel, 14, -182, 292, 83, 0.13, 0.11, 0.065)

    panel.StandardLabel = CreateText(
        panel, "GameFontHighlightSmall", 23, -192,
        GRAY .. "Standard price" .. RESET
    )

    panel.StandardPrice = RightText(
        panel, "GameFontHighlight", -190
    )

    panel.StandardPrice:SetTextColor(0.60, 0.60, 0.60)

    panel.Strike = panel:CreateTexture(nil, "OVERLAY")
    panel.Strike:SetColorTexture(0.65, 0.65, 0.65, 1)
    panel.Strike:SetHeight(1)
    panel.Strike:SetPoint("LEFT", panel.StandardPrice, "LEFT", 0, 0)

    panel.AddonLabel = CreateText(
        panel, "GameFontNormal", 23, -214,
        GOLD .. "NewCraft+ price" .. RESET
    )

    panel.AddonPrice = RightText(
        panel, "GameFontNormalLarge", -211
    )

    panel.AddonPrice:SetTextColor(241/255, 196/255, 15/255)

    panel.Savings = CreateText(
        panel, "GameFontHighlightSmall", 23, -241, ""
    )

    panel.Discount = RightText(
        panel, "GameFontNormal", -238
    )

    panel.Discount:SetTextColor(0.33, 0.87, 0.53)

    -- ORDER PROTECTION

    panel.ProtectionTitle = CreateText(
        panel, "GameFontHighlightSmall", 14, -278,
        GOLD .. "ORDER PROTECTION" .. RESET
    )

    panel.CheckCrafter = CreateStatusRow(panel, -296)
    panel.CheckCommission = CreateStatusRow(panel, -314)
    panel.CheckMaterials = CreateStatusRow(panel, -332)
    panel.CheckReagentQuality = CreateStatusRow(panel, -350)
    panel.CheckMinimumQuality = CreateStatusRow(panel, -368)

    -- PREPARE BUTTON

    local button = CreateFrame(
        "Button", nil, panel, "BackdropTemplate"
    )

    panel.OrderButton = button

    button:SetSize(292, 32)
    button:SetPoint("BOTTOM", panel, "BOTTOM", 0, 27)

    Backdrop(button)

    button:SetBackdropColor(241/255, 196/255, 15/255, 1)
    button:SetBackdropBorderColor(1, 0.88, 0.35, 1)

    button.Text = button:CreateFontString(
        nil, "OVERLAY", "GameFontNormal"
    )

    button.Text:SetPoint("CENTER")
    button.Text:SetTextColor(0.06, 0.06, 0.06)
    button.Text:SetText("Prepare Personal Order")

    button:SetScript("OnClick", ApplyPersonalOrder)

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("NewCraft+")

        GameTooltip:AddLine(
            "Automatically selects your crafter and applies the verified discount.",
            1, 1, 1, true
        )

        GameTooltip:AddLine(
            "Review materials and minimum quality before submitting.",
            1, 0.72, 0.30, true
        )

        GameTooltip:AddLine(
            "Orders are never submitted automatically.",
            0.6, 0.6, 0.6, true
        )

        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- FOOTER

    panel.Footer = panel:CreateFontString(
        nil, "OVERLAY", "GameFontHighlightSmall"
    )

    panel.Footer:SetPoint("BOTTOM", panel, "BOTTOM", 0, 8)

    panel.Footer:SetText(
        GRAY .. "NewCraft+ v" .. NC.Config.Version .. RESET
    )

    -- LIVE UPDATE

    panel.Elapsed = 0

    panel:SetScript("OnUpdate", function(self, elapsed)
        self.Elapsed = self.Elapsed + elapsed

        if self.Elapsed < NC.Config.RefreshInterval then
            return
        end

        self.Elapsed = 0

        if RefreshPanel then RefreshPanel() end
    end)

    if NC.InitOrderProgress then

        NC.InitOrderProgress(panel)

    end

    panel:Hide()

    return panel
end

-- SMART BUTTON STATE

local function UpdateSmartButton(
    form, price, special, crafterOK, commissionOK
)
    local button = panel.OrderButton

    if form.pendingOrderPlacement or not price.verified then
        button:SetEnabled(false)
        button:SetBackdropColor(0.35, 0.35, 0.35, 1)
        button:SetBackdropBorderColor(0.40, 0.40, 0.40, 1)

        button.Text:SetText(
            form.pendingOrderPlacement
            and "Please wait..."
            or special.spark
            and "Select Spark to confirm price"
            or "Price not confirmed"
        )

        return
    end

    button:SetEnabled(true)

    if crafterOK and commissionOK then
        button:SetBackdropColor(0.33, 0.87, 0.53, 1)
        button:SetBackdropBorderColor(0.45, 0.95, 0.60, 1)
        button.Text:SetText("Personal Order Prepared")
    else
        button:SetBackdropColor(241/255, 196/255, 15/255, 1)
        button:SetBackdropBorderColor(1, 0.88, 0.35, 1)
        local commissionState =

            NC.GetCommissionProtectionState(

                form,

                price.commission

            )

        if crafterOK

            and commissionState.status == "LOW" then

            button.Text:SetText(

                "Fix Commission"

            )

        else

            button.Text:SetText(

                "Prepare Personal Order"

            )

        end
    end
end

-- DYNAMIC PRICE PREVIEW AND TIPS

local function UpdatePrices(price, special, form, entry)
    local standard = price.standard or price.preview
    local commission = price.commission or price.previewCommission

    local label =
        price.pvp and "Standard (PvP)"
        or price.level and ("Standard (ilvl " .. price.level .. ")")
        or "Standard price"

    if not price.verified then
        label = "Standard price from"
    end

    panel.StandardLabel:SetText(GRAY .. label .. RESET)

    panel.AddonLabel:SetText(
        GOLD ..
        (price.verified and "NewCraft+ price" or "NewCraft+ price from") ..
        RESET
    )

    panel.StandardPrice:SetText(
        standard and FormatGold(standard * 10000) or "--"
    )

    panel.AddonPrice:SetText(
        commission and FormatGold(commission) or "--"
    )

    panel.Strike:SetWidth(
        math.max(1, panel.StandardPrice:GetStringWidth())
    )

    panel.Strike:SetShown(price.verified)

    if price.verified then
        local actual = GetCommission(form)

        local tipped =
            CheckCrafter(form, entry)
            and actual
            and actual > price.commission

        local paid = tipped and actual or price.commission

        local saved = math.max(
            0,
            price.standard * 10000 - paid
        )

        if tipped then
            panel.Savings:SetText(
                GREEN ..
                "Tip + " ..
                FormatGold(actual - price.commission) ..
                RESET
            )

            panel.Discount:SetText(
                GREEN .. "Save " .. FormatGold(saved) .. RESET
            )
        else
            panel.Savings:SetText(
                GREEN .. "You save " .. FormatGold(saved) .. RESET
            )

            panel.Discount:SetText("-" .. NC.Config.Discount .. "%")
        end
    else
        panel.Savings:SetText(
            ORANGE ..
            (
                special.spark
                and "Select a Spark to confirm price."
                or "Select reagents to confirm price."
            ) ..
            RESET
        )

        panel.Discount:SetText("-" .. NC.Config.Discount .. "%")
    end
end

-- SMART SHOPPING PRICE SYNCHRONIZATION

local function SyncShoppingPrice(form, price, entry)
    local S = NC.Shopping

    if not S or form.pendingOrderPlacement then
        return
    end

    local tracked = S.GetTrackedRecipe()

    if not S.MatchesForm(tracked, form) then
        return
    end

    local actual = GetCommission(form)

    tracked.commission =
        price.verified
        and (
            CheckCrafter(form, entry)
            and actual
            and actual > price.commission
            and actual
            or price.commission
        )
        or nil

    tracked.standardPrice =
        price.verified
        and math.floor(price.standard * 10000)
        or nil
end

-- ================================================================
-- SMART AUTO COMMISSION
-- ================================================================

local function AutoFillCommission(
    form,
    recipeID,
    recraft,
    entry,
    price,
    crafterOK,
    isTest
)

    if isTest
        or not crafterOK
        or price.verified ~= true
        or InCombatLockdown()
        or form.pendingOrderPlacement
        or form.committed
        or panel.NCAutoCommissionBusy then

        return

    end

    local expected =
        CommissionNumber(price.commission)

    if not expected or expected <= 0 then
        return
    end

    local state =
        NC.GetCommissionProtectionState(
            form,
            expected
        )

    if state.actual == nil then
        return
    end

    -- Only initialize once per order and verified price.

    local previous = panel.NCAutoCommission

    if previous
        and previous.form == form
        and previous.order == form.order
        and previous.transaction == form.transaction
        and previous.recipeID == recipeID
        and previous.recraft == recraft
        and previous.crafter == entry.crafter
        and previous.expected == expected then

        return

    end

    panel.NCAutoCommission = {

        form = form,

        order = form.order,

        transaction = form.transaction,

        recipeID = recipeID,

        recraft = recraft,

        crafter = entry.crafter,

        expected = expected

    }

    -- Preserve existing commission and voluntary tips.

    if state.actual ~= 0 then
        return
    end

    local input =
        form.PaymentContainer
        and form.PaymentContainer.TipMoneyInputFrame

    if not input
        or type(input.SetAmount) ~= "function" then

        return

    end

    panel.NCAutoCommissionBusy = true

    local ok = pcall(function()

        input:SetAmount(expected)

        if form.UpdateTotalPrice then

            form:UpdateTotalPrice()

        end

        if form.UpdateListOrderButton then

            form:UpdateListOrderButton()

        end

    end)

    panel.NCAutoCommissionBusy = false

    if not ok then
        return
    end

end

-- NC_AUTO_PREPARE_AFTER_SPARK

function NC.PrepareAfterSpark(expectedForm)

    if InCombatLockdown()
        or not panel
        or panel.NCAutoCommissionBusy then

        return

    end

    local form, id = GetCurrentOrder()

    if not form
        or form ~= expectedForm
        or form.pendingOrderPlacement
        or form.committed
        or not form.transaction
        or form.order.orderType
            ~= Enum.CraftingOrderType.Personal then

        return

    end

    local entry, isTest = NC.GetCatalogEntry(id)

    if not entry
        or isTest
        or type(entry.crafter) ~= "string"
        or entry.crafter == "" then

        return

    end

    local price = NC.GetRecipePriceState(form, entry)

    local amount =
        price and CommissionNumber(price.commission)

    if not price
        or price.verified ~= true
        or not amount
        or amount <= 0 then

        return

    end

    local recipient = form.OrderRecipientTarget

    local text = SafeCall(recipient, "GetText")

    local actual = GetCommission(form)

    if type(text) ~= "string"
        or actual == nil then

        return

    end

    -- Preserve manually selected crafters and commissions.

    local blank = not text:find("%S")

    if (blank and actual ~= 0)
        or (not blank and not CheckCrafter(form, entry)) then

        return

    end

    local money =
        form.PaymentContainer
        and form.PaymentContainer.TipMoneyInputFrame

    if not recipient
        or type(recipient.SetText) ~= "function"
        or not money
        or type(money.SetAmount) ~= "function" then

        return

    end

    local order = form.order
    local tx = form.transaction

    local function SameForm()

        return GetCurrentOrder() == form
            and form.order == order
            and form.transaction == tx
            and not form.pendingOrderPlacement
            and not form.committed

    end

    panel.NCAutoCommissionBusy = true

    local ok, err = pcall(function()

        -- Select the configured crafter.

        if blank then

            recipient:SetText(entry.crafter)

            -- NC_RECRAFT_RECIPIENT_FIX

            if recipient.ClearFocus then

                recipient:ClearFocus()

            end

            if recipient.SetCursorPosition then

                recipient:SetCursorPosition(0)

            end

        end

        if not SameForm()
            or not CheckCrafter(form, entry) then

            return

        end

        -- Apply the verified commission.

        if GetCommission(form) == 0 then

            money:SetAmount(amount)

        end

        if not SameForm() then
            return
        end

        -- Apply minimum quality only when unset.

        local AP = NC.AdvancedProtection

        if form.order.minQuality == 1
            and AP
            and AP.ApplyMinimumQuality then

            AP.ApplyMinimumQuality()

        end

        if not SameForm() then
            return
        end

        SafeCall(form, "UpdateTotalPrice")

        SafeCall(form, "UpdateListOrderButton")

    end)

    panel.NCAutoCommissionBusy = false

    if not ok then

        Print("Auto prepare: " .. tostring(err))

    end

    if SameForm() and RefreshPanel then

        RefreshPanel()

    end

end

-- ================================================================
-- NC_SMART_FIX_COMMISSION
-- ================================================================

function NC.GetFixableCommission(expectedForm)

    if InCombatLockdown() then
        return nil
    end

    local form, id = GetCurrentOrder()

    if not form
        or form ~= expectedForm
        or not form.order
        or not form.transaction
        or form.pendingOrderPlacement
        or form.committed
        or form.order.orderType
            ~= Enum.CraftingOrderType.Personal then

        return nil

    end

    local entry, isTest = NC.GetCatalogEntry(id)

    if not entry
        or isTest
        or not CheckCrafter(form, entry) then

        return nil

    end

    local price =
        NC.GetRecipePriceState(form, entry)

    if not price
        or price.verified ~= true then

        return nil

    end

    local expected =
        CommissionNumber(price.commission)

    if not expected or expected <= 0 then

        return nil

    end

    local state =
        NC.GetCommissionProtectionState(
            form,
            expected
        )

    if not state
        or type(state.actual) ~= "number"
        or state.actual < 0
        or state.actual >= expected then

        return nil

    end

    local input =
        form.PaymentContainer
        and form.PaymentContainer.TipMoneyInputFrame

    if not input
        or type(input.SetAmount) ~= "function" then

        return nil

    end

    return expected, input

end

function NC.FixOrderCommission(form)

    local expected, input =
        NC.GetFixableCommission(form)

    if not expected or not input then

        return false

    end

    local order = form.order
    local transaction = form.transaction

    local ok = pcall(function()

        input:SetAmount(expected)

        if GetCurrentOrder() ~= form
            or form.order ~= order
            or form.transaction ~= transaction then

            return

        end

        SafeCall(form, "UpdateTotalPrice")

        SafeCall(form, "UpdateListOrderButton")

    end)

    if not ok
        or GetCurrentOrder() ~= form
        or form.order ~= order
        or form.transaction ~= transaction then

        return false

    end

    return GetCommission(form) == expected

end

-- ================================================================
-- NC_SMART_AUTO_RECRAFT
-- ================================================================

local function AutoPrepareRecraft(
    form,
    recipeID,
    recraft,
    entry,
    price,
    isTest
)

    if not recraft
        or isTest
        or not panel
        or not form.order
        or not form.transaction
        or not form.recraftGUID
        or not price
        or price.verified ~= true
        or InCombatLockdown()
        or panel.NCAutoCommissionBusy
        or form.pendingOrderPlacement
        or form.committed
        or form.order.orderType
            ~= Enum.CraftingOrderType.Personal then

        return

    end

    local expected =
        CommissionNumber(price.commission)

    if not expected or expected <= 0 then

        return

    end

    if type(entry.crafter) ~= "string"
        or entry.crafter == "" then

        return

    end

    -- Initialize only once per recraft transaction.

    local old = panel.NCAutoRecraft

    if old
        and old.form == form
        and old.order == form.order
        and old.transaction == form.transaction
        and old.recipeID == recipeID
        and old.guid == form.recraftGUID then

        return

    end

    local token = {

        form = form,

        order = form.order,

        transaction = form.transaction,

        recipeID = recipeID,

        guid = form.recraftGUID

    }

    panel.NCAutoRecraft = token

    -- Wait until Blizzard finishes initializing the form.
    -- This is a single callback, not a repeating ticker.

    C_Timer.After(0,function()

        if panel.NCAutoRecraft ~= token
            or InCombatLockdown()
            or panel.NCAutoCommissionBusy then

            return

        end

        local function SameOrder()

            local f, id, isRecraft =
                GetCurrentOrder()

            return f == form
                and id == recipeID
                and isRecraft
                and form.order == token.order
                and form.transaction == token.transaction
                and form.recraftGUID == token.guid
                and not form.pendingOrderPlacement
                and not form.committed
                and form.order.orderType
                    == Enum.CraftingOrderType.Personal

        end

        if not SameOrder() then

            return

        end

        -- Revalidate the catalog and price.

        local currentEntry, test =
            NC.GetCatalogEntry(recipeID)

        if not currentEntry or test then

            return

        end

        local currentPrice =
            NC.GetRecipePriceState(
                form,
                currentEntry
            )

        if not currentPrice
            or currentPrice.verified ~= true
            or CommissionNumber(
                currentPrice.commission
            ) ~= expected then

            return

        end

        local recipient =
            form.OrderRecipientTarget

        local text =
            SafeCall(recipient,"GetText")

        local actual =
            CommissionNumber(
                GetCommission(form)
            )

        if type(text) ~= "string"
            or actual == nil
            or SafeCall(recipient,"HasFocus") then

            return

        end

        local blank =
            not text:find("%S")

        -- Never replace another crafter or overwrite
        -- manually entered commission and voluntary tips.

        if blank and actual ~= 0 then

            return

        end

        if not blank
            and not CheckCrafter(
                form,
                currentEntry
            ) then

            return

        end

        -- Reuse the existing verified preparation routine.

        local ok, err = pcall(
            NC.PrepareAfterSpark,
            form
        )

        if not ok then

            Print(
                "Auto Recraft: " ..
                tostring(err)
            )

            return

        end

        if not SameOrder()
            or not CheckCrafter(
                form,
                currentEntry
            ) then

            return

        end

        -- Set minimum quality only if still unset.

        local quality =
            form.order.minQuality

        local AP =
            NC.AdvancedProtection

        if (quality == 0 or quality == 1)
            and AP
            and type(AP.ApplyMinimumQuality) == "function" then

            pcall(
                AP.ApplyMinimumQuality
            )

        end

        if SameOrder()
            and RefreshPanel then

            RefreshPanel()

        end

    end)

end

-- REFRESH PANEL

RefreshPanel = function()
    local form, recipeID, recraft = GetCurrentOrder()

    if not form then
        if panel then panel:Hide() end
        return
    end

    local entry, isTest = NC.GetCatalogEntry(recipeID)

    if not entry then
        if panel then panel:Hide() end
        return
    end

    CreatePanel(form)

    local price = NC.GetRecipePriceState(form, entry)
    local special = NC.GetMissingSpecialReagents(form)

    panel.ItemName:SetText(
        "|cFFA335EE" ..
        (entry.name or GetRecipeName(form, recipeID)) ..
        RESET
    )

    local kind = recraft and "Recraft" or "New Craft"

    if price.pvp then
        kind = recraft and "PvP Recraft" or "PvP Craft"
    end

    panel.ItemDescription:SetText(
        GRAY .. GetProfessionName(form, entry) .. " - " .. kind .. RESET
    )

    if panel.LastRecipeID ~= recipeID
        or panel.LastRecraft ~= recraft then

        panel.ItemIcon:SetTexture(GetItemIcon(form, recipeID))
        panel.LastRecipeID = recipeID
        panel.LastRecraft = recraft
    end

    panel.CrafterName:SetText(
        WHITE .. tostring(entry.crafter or "Unknown") .. RESET
    )

    local A = NC.Availability

    local status =
        A and Safe(A.GetStatus, entry.crafter)
        or "UNKNOWN"

    local color =
        A and A.Colors and A.Colors[status]
        or "999999"

    panel.CrafterStatus:SetText("|cFF" .. color .. status .. RESET)

    if NC.Community then

        NC.Community.Hint(

            panel.CrafterStatus,

            status

        )

    end

    UpdatePrices(price, special, form, entry)

    AutoPrepareRecraft(
        form,
        recipeID,
        recraft,
        entry,
        price,
        isTest
    )

    local crafterOK, crafterText = CheckCrafter(form, entry)

    AutoFillCommission(
        form,
        recipeID,
        recraft,
        entry,
        price,
        crafterOK,
        isTest
    )

    local commissionOK, commissionText =
        CheckCommission(form, price.commission)

    local materialsOK, materialsText = CheckMaterials(form)

    if special.spark then
        materialsOK = false
        materialsText = "Spark required"
    elseif special.heraldry then
        materialsOK = false
        materialsText = "Competitor's Heraldry required"
    end

    local qualityOK, qualityText =
        CheckMaterialQuality(form, materialsOK)

    local minimumOK, minimumText =
        CheckMinimumQuality(form, entry)

    SetStatusRow(panel.CheckCrafter, crafterOK, crafterText)
    SetStatusRow(panel.CheckCommission, commissionOK, commissionText)
    SetStatusRow(panel.CheckMaterials, materialsOK, materialsText)
    SetStatusRow(panel.CheckReagentQuality, qualityOK, qualityText)
    SetStatusRow(panel.CheckMinimumQuality, minimumOK, minimumText)

    UpdateSmartButton(form, price, special, crafterOK, commissionOK)

    SyncShoppingPrice(form, price, entry)

    panel.Footer:SetText(
        isTest
        and (RED .. "LOCAL TEST ENTRY" .. RESET)
        or (GRAY .. "NewCraft+ v" .. NC.Config.Version .. RESET)
    )

    panel:Show()
end

NC.RefreshCatalogPanel = RefreshPanel

-- BLIZZARD INTEGRATION

local function Install()
    if installed then return end

    local form = GetOrderForm()

    if not form or type(form.Init) ~= "function" then
        return
    end

    CreatePanel(form)

    form:HookScript("OnShow", RefreshPanel)

    form:HookScript("OnHide", function()
        if panel then panel:Hide() end
    end)

    hooksecurefunc(form, "Init", RefreshPanel)

    if type(form.SetRecraftItemGUID) == "function" then
        hooksecurefunc(form, "SetRecraftItemGUID", RefreshPanel)
    end

    installed = true

    RefreshPanel()

    -- NEWCRAFT CLEAN STARTUP
end

-- SLASH COMMANDS

SLASH_NEWCRAFTORDERPLUS1 = "/nco"
SLASH_NEWCRAFTORDERPLUS2 = "/orderplus"

SlashCmdList.NEWCRAFTORDERPLUS = function(message)
    local command, args = (message or "")
        :match("^%s*(%S*)%s*(.-)%s*$")

    command = (command or ""):lower()

    if command == "info" then
        local form, id, recraft = GetCurrentOrder()

        if not form then
            Print("Open a Crafting Order first.")
            return
        end

        Print("Recipe ID: " .. GOLD .. id .. RESET)
        Print("Item: " .. GetRecipeName(form, id))
        Print("Profession: " .. GetProfessionName(form))
        Print("Order type: " .. (recraft and "Recraft" or "New Craft"))
        Print("Minimum quality index: " .. tostring(form.order.minQuality))

        Print(
            "Available quality options: " ..
            tostring(type(form.minQualityIDs) == "table"
                and #form.minQualityIDs or 0)
        )

    elseif command == "test" then
        local form, id = GetCurrentOrder()

        if not form then
            Print("Open a Crafting Order first.")
            return
        end

        local crafter, craft, recraft =
            args:match("^(%S+)%s+(%d+)%s*(%d*)$")

        craft = tonumber(craft)
        recraft = tonumber(recraft)

        if not crafter
            or not crafter:find("-", 1, true)
            or not craft
            or craft <= 0
            or craft > 9999999
            or (recraft and (recraft <= 0 or recraft > 9999999)) then

            Print("Usage: /nco test Character-Realm 5000 3000")
            return
        end

        InitializeDatabase()

        NewCraftOrderPlusDB.testCatalog[id] = {
            name = GetRecipeName(form, id),
            profession = GetProfessionName(form),
            crafter = crafter,
            craftPrice = craft,
            recraftPrice = recraft,
            minQuality = "max"
        }

        Print(GREEN .. "Local test recipe added." .. RESET)
        Print("Recipe ID: " .. id)
        Print("Crafter: " .. crafter)

        RefreshPanel()

    elseif command == "quality" then
        local form, id = GetCurrentOrder()

        if not form then
            Print("Open a Crafting Order first.")
            return
        end

        local entry, isTest = NC.GetCatalogEntry(id)

        if not entry or not isTest then
            Print("Select a local test recipe.")
            return
        end

        local rule = (args or ""):lower()

        if rule ~= "max" and rule ~= "none" then
            rule = tonumber(rule)

            if not rule or rule < 1 or rule % 1 ~= 0 then
                Print("Usage: /nco quality max|none|index")
                return
            end
        end

        entry.minQuality = rule

        Print("Minimum quality rule: " .. GOLD .. tostring(rule) .. RESET)

        RefreshPanel()

    elseif command == "clear" then
        InitializeDatabase()

        NewCraftOrderPlusDB.testCatalog = {}

        RefreshPanel()

        Print("All local test recipes removed.")

    elseif command == "refresh" then
        Install()
        RefreshPanel()

        Print("Panel refreshed.")

    else
        Print("Version " .. NC.Config.Version)
        Print("/nco info - Show selected recipe information")
        Print("/nco test Character-Realm 5000 3000")
        Print("/nco quality max|none|index")
        Print("/nco clear - Remove test recipes")
        Print("/nco refresh - Refresh addon")
    end
end

-- EVENTS

local events = CreateFrame("Frame")

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("BAG_UPDATE_DELAYED")

events:SetScript("OnEvent", function(self, event, loadedAddon)
    if event == "ADDON_LOADED" then
        if loadedAddon == ADDON_NAME then
            InitializeDatabase()
            C_Timer.After(0, Install)

        elseif loadedAddon == "Blizzard_ProfessionsCustomerOrders" then
            C_Timer.After(0, Install)
        end

    elseif event == "PLAYER_LOGIN" then
        InitializeDatabase()
        Install()

        -- NEWCRAFT CLEAN STARTUP
        -- NEWCRAFT CLEAN STARTUP

    elseif event == "BAG_UPDATE_DELAYED" then
        if panel and panel:IsShown() then
            RefreshPanel()
        end
    end
end)