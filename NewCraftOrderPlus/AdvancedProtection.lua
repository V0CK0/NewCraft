local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- ADVANCED ORDER PROTECTION v0.9.5
-- CLEAN MATERIAL DETAILS
-- ================================================================


NC.AdvancedProtection = {}

local AP = NC.AdvancedProtection
local S = NC.Shopping

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local ORANGE = "|cFFFFB74D"
local GRAY = "|cFF999999"
local RESET = "|r"

local PADDING = 14
local BUTTON_HEIGHT = 34
local BUTTON_GAP = 6

local DETAILS_TOP = 342
local MAX_VISIBLE_ISSUES = 5

local panelData
local pendingPlacement
local placementHooked = false

-- ================================================================
-- HELPERS
-- ================================================================

local function Print(message)
    print(GOLD .. "[NewCraft+] " .. RESET .. tostring(message))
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
-- CHARACTER NAME NORMALIZATION
-- ================================================================

local function NameKey(name)

    if type(name) ~= "string" or name == "" then
        return nil
    end

    name = name:gsub("%s+", "")

    if not name:find("-", 1, true) then

        local realm = GetNormalizedRealmName()

        if not realm or realm == "" then
            return nil
        end

        name = name .. "-" .. realm
    end

    return name:gsub("'", ""):lower()
end

-- ================================================================
-- CURRENT SUPPORTED ORDER
-- ================================================================

local function CurrentOrder()

    local form = S.GetCurrentForm()

    if not form or not form.order then
        return nil
    end

    local recipeID = tonumber(form.order.spellID)

    if not recipeID then
        return nil
    end

    local entry, isTest = NC.GetCatalogEntry(recipeID)

    if not entry then
        return nil
    end

    return form, entry, isTest == true
end

-- ================================================================
-- EXPECTED MINIMUM QUALITY
-- ================================================================

function AP.GetExpectedQuality(form, entry)

    local ids = form.minQualityIDs

    if type(ids) ~= "table" or #ids == 0 then
        return nil, "Not applicable"
    end

    local rule

    if NC.GetMinimumQualityRule then
        rule = NC.GetMinimumQualityRule(entry)
    else
        rule =
            entry.minQuality
            or NC.Config.DefaultMinimumQuality
            or "max"
    end

    local expected

    if rule == "max" then
        expected = #ids
    elseif rule == "none" then
        expected = 1
    else
        expected = tonumber(rule)
    end

    if not expected
        or expected % 1 ~= 0
        or expected < 1
        or expected > #ids then

        return nil, "Invalid catalog quality rule"
    end

    return expected
end

-- ================================================================
-- AUTOMATIC MINIMUM QUALITY
-- ================================================================

function AP.ApplyMinimumQuality()

    local form, entry = CurrentOrder()

    if not form or form.pendingOrderPlacement then
        return false
    end

    if form.order.orderType ~= Enum.CraftingOrderType.Personal then
        return false
    end

    local expected, reason = AP.GetExpectedQuality(form, entry)

    if not expected then

        if reason == "Invalid catalog quality rule" then
            Print(RED .. reason .. RESET)
        end

        return false
    end

    if form.order.minQuality == expected then
        return true
    end

    if type(form.SetMinimumQualityIndex) ~= "function" then
        return false
    end

    local ok = pcall(
        form.SetMinimumQualityIndex,
        form,
        expected
    )

    if not ok then

        Print(
            RED ..
            "Could not set minimum quality automatically." ..
            RESET
        )

        return false
    end

    local dropdown =
        form.MinimumQuality
        and form.MinimumQuality.Dropdown

    if dropdown and dropdown.GenerateMenu then
        Safe(dropdown.GenerateMenu, dropdown)
    elseif form.SetupQualityDropdown then
        Safe(form.SetupQualityDropdown, form)
    end

    Safe(form.UpdateListOrderButton, form)

    return form.order.minQuality == expected
end

-- ================================================================
-- CHECK CRAFTER
-- ================================================================

local function CheckCrafter(form, entry)

    if form.order.orderType ~= Enum.CraftingOrderType.Personal then
        return false
    end

    local target = form.OrderRecipientTarget

    if not target or not target.GetText then
        return false
    end

    local selected = NameKey(Safe(target.GetText, target))
    local expected = NameKey(entry.crafter)

    return selected ~= nil
        and expected ~= nil
        and selected == expected
end

-- ================================================================
-- SMART TIPS
-- ================================================================

local function CheckCommission(form, entry)

    local priceState =

        Safe(

            NC.GetRecipePriceState,

            form,

            entry

        )

    local expected

    if type(priceState) == "table"

        and priceState.verified == true then

        expected =
            priceState.commission

    end

    local state =

        NC.GetCommissionProtectionState(

            form,

            expected

        )

    return

        state.valid,

        state.status,

        state.difference

end

-- ================================================================
-- CHECK MINIMUM QUALITY
-- ================================================================

local function CheckMinimumQuality(form, entry)

    local expected, reason = AP.GetExpectedQuality(form, entry)

    if not expected then
        return reason == "Not applicable"
    end

    return form.order.minQuality == expected
end

-- ================================================================
-- MATERIAL CHECKS
-- ================================================================

local function AddIssue(issues, name, detail, color)

    issues[#issues + 1] = {
        name = name or "Unknown material",
        detail = detail,
        color = color or RED
    }
end

local function CheckMaterials(form)

    local result = {
        issues = {},
        missing = 0,
        lowQuality = 0,
        unknown = false
    }

    local ok, plan = pcall(S.GetSlotPlan, form)

    if not ok or type(plan) ~= "table" then

        result.unknown = true

        AddIssue(
            result.issues,
            "Material information",
            "Unavailable",
            ORANGE
        )

        return result
    end

    for _, slot in ipairs(plan) do

        if not slot.retained then

            if slot.complete == nil then

                result.unknown = true

                AddIssue(
                    result.issues,
                    slot.name,
                    "Check manually",
                    ORANGE
                )

            elseif not slot.complete then

                result.missing = result.missing + 1

                local detail = "Not provided"

                if slot.variable then

                    detail = "Select reagent"

                elseif type(slot.allocated) == "number"
                    and type(slot.required) == "number"
                    and slot.required > 0 then

                    detail =
                        tostring(slot.allocated) ..
                        "/" ..
                        tostring(slot.required)
                end

                AddIssue(
                    result.issues,
                    slot.name,
                    detail,
                    RED
                )
            end

            if slot.lowQuality then

                result.lowQuality = result.lowQuality + 1

                AddIssue(
                    result.issues,
                    slot.name,
                    "Low quality",
                    ORANGE
                )

            elseif slot.qualityUnknown then

                result.unknown = true

                AddIssue(
                    result.issues,
                    slot.name,
                    "Check quality",
                    ORANGE
                )
            end
        end
    end

    local tx = form.transaction

    local dependencies = tx and Safe(
        tx.HasMissingDependentReagents,
        tx
    )

    if dependencies == true then

        result.missing = result.missing + 1

        AddIssue(
            result.issues,
            "Required dependency",
            "Missing",
            RED
        )

    elseif dependencies == nil then

        result.unknown = true
    end

    return result
end

-- ================================================================
-- BLIZZARD ORDER BUTTON
-- ================================================================

local function NativeOrderReady(form)

    local button =
        form.PaymentContainer
        and form.PaymentContainer.ListOrderButton

    return button
        and button.IsEnabled
        and button:IsEnabled() == true
        or false
end

-- ================================================================
-- FINAL ORDER CHECK
--
-- ALL PROTECTION CHECKS REMAIN ACTIVE.
-- ================================================================

function AP.Evaluate()

    local form, entry, isTest = CurrentOrder()

    if not form then
        return nil
    end

    local result = CheckMaterials(form)
    local crafter = NameKey(entry.crafter)

    result.crafter = CheckCrafter(form, entry)
    result.commission,
    result.commissionState,
    result.commissionDifference =

        CheckCommission(form, entry)
    result.quality = CheckMinimumQuality(form, entry)
    result.nativeReady = NativeOrderReady(form)

    result.isTest =
        isTest
        or (
            crafter
            and crafter:match("^crafter%-")
        ) ~= nil

    result.prepared =
        result.crafter
        and result.commission
        and result.quality

    result.ready =
        result.prepared
        and result.missing == 0
        and result.lowQuality == 0
        and not result.unknown
        and result.nativeReady
        and not form.pendingOrderPlacement

    if form.pendingOrderPlacement then

        result.state = "SENDING"
        result.title = "ORDER SUBMITTED"
        result.description = "Waiting for server confirmation."

    elseif result.ready and result.isTest then

        result.state = "PREPARED"
        result.title = "TEST ORDER READY"
        result.description = "Test recipient - do not submit."

    elseif result.ready then

        result.state = "READY"
        result.title = "READY TO PLACE ORDER"
        result.description = "Required checks passed."

    elseif result.prepared
        and result.missing > 0
        and result.lowQuality == 0 then

        result.state = "PREPARED"
        result.title = "ORDER PREPARED"
        result.description = "Waiting for required materials."

    else

        result.state = "NOT_READY"
        result.title = "ORDER NOT READY"

        if not result.crafter then

            result.description = "Check the crafting recipient."

        elseif not result.commission then

            if result.commissionState == "LOW" then

                result.description =

                    "Commission too low: " ..

                    NC.FormatCommissionDifference(

                        result.commissionDifference

                    ) ..

                    " missing."

            elseif result.commissionState == "UNVERIFIED" then

                result.description =
                    "Commission price not confirmed."

            else

                result.description =
                    "Check the crafting commission."

            end

        elseif not result.quality then

            result.description = "Check minimum item quality."

        elseif result.lowQuality > 0 then

            result.description = "Replace low quality materials."

        elseif result.missing > 0 then

            result.description = "Add the required materials."

        elseif result.unknown then

            result.state = "PREPARED"
            result.title = "VERIFY ORDER"
            result.description = "Some checks require manual review."

        else

            result.description = "Check Blizzard order requirements."
        end
    end

    return result
end

-- ================================================================
-- STATUS COLORS
-- ================================================================

local colors = {

    READY = {
        border = {0.33, 0.87, 0.53},
        bg = {0.09, 0.20, 0.14},
        text = GREEN
    },

    PREPARED = {
        border = {0.945, 0.769, 0.059},
        bg = {0.16, 0.13, 0.055},
        text = GOLD
    },

    SENDING = {
        border = {0.35, 0.60, 0.90},
        bg = {0.08, 0.13, 0.20},
        text = "|cFF60A5FA"
    },

    NOT_READY = {
        border = {1, 0.40, 0.40},
        bg = {0.20, 0.08, 0.09},
        text = RED
    }
}

-- ================================================================
-- UI HELPERS
-- ================================================================

local function Backdrop(frame)

    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1
    })
end

local function Text(parent, font)

    local text = parent:CreateFontString(
        nil,
        "OVERLAY",
        font or "GameFontHighlightSmall"
    )

    text:SetJustifyH("LEFT")

    return text
end

-- ================================================================
-- NC_RC3_UI_REFRESH
-- ================================================================

local function SetWidthIfChanged(region, width)

    if math.abs(
        region:GetWidth() - width
    ) > 0.01 then

        region:SetWidth(width)

    end

end

local function SetTextIfChanged(region, text)

    if region:GetText() ~= text then

        region:SetText(text)

    end

end

local function Anchor(region, parent, x, y)

    -- Check the actual anchors, not cached positions.
    -- Other modules may have moved this element.

    if region:GetNumPoints() == 1 then

        local a,b,c,ox,oy =
            region:GetPoint(1)

        if a == "TOPLEFT"
            and b == parent
            and c == "TOPLEFT"
            and math.abs((ox or 0)-x) < 0.01
            and math.abs((oy or 0)+y) < 0.01 then

            return

        end

    end

    region:ClearAllPoints()

    region:SetPoint(

        "TOPLEFT",

        parent,

        "TOPLEFT",

        x,

        -y

    )

end

-- ================================================================
-- HIDE CORE PROTECTION UI
--
-- Core.lua continues calculating every check.
-- ================================================================

local function HideCoreChecks(panel)

    local elements = {
        "ProtectionTitle",
        "CheckCrafter",
        "CheckCommission",
        "CheckMaterials",
        "CheckReagentQuality",
        "CheckMinimumQuality",
        "NewCraftActionSeparator"
    }

    for _, name in ipairs(elements) do

        local region = panel[name]

        if region then
            region:SetAlpha(0)
        end
    end

    local toggle = _G.NewCraftProtectionToggle

    if toggle then
        toggle:Hide()
    end
end

-- ================================================================
-- DETAILED PROTECTION TOOLTIP
-- ================================================================

local function ShowDetailsTooltip(self)

    local result = AP.Evaluate()

    if not result then
        return
    end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")

    GameTooltip:SetText(
        "NewCraft+ Order Protection",
        1,
        0.82,
        0
    )

    local function Check(ok, positive, negative)

        if ok then

            GameTooltip:AddLine(
                positive,
                0.33, 0.87, 0.53,
                false
            )

        else

            GameTooltip:AddLine(
                negative,
                1, 0.4, 0.4,
                false
            )
        end
    end

    Check(
        result.crafter,
        "Correct crafter",
        "Incorrect or missing crafter"
    )

    Check(
        result.commission,
        "Correct commission / voluntary tip accepted",
        "Incorrect or unverified commission"
    )

    Check(
        result.quality,
        "Correct minimum quality",
        "Incorrect minimum quality"
    )

    for _, issue in ipairs(result.issues) do

        GameTooltip:AddDoubleLine(
            issue.name,
            issue.color .. issue.detail .. RESET,
            1, 1, 1,
            1, 1, 1
        )
    end

    if not result.nativeReady then

        GameTooltip:AddLine(
            "Blizzard Place Order is not ready.",
            1, 0.72, 0.3,
            false
        )
    end

    if result.isTest then

        GameTooltip:AddLine(
            "Local test entry - verify recipient and price!",
            1, 0.45, 0.45,
            false
        )
    end

    GameTooltip:AddLine(
        "Review optional reagents before submitting.",
        0.65, 0.65, 0.65,
        false
    )

    GameTooltip:Show()
end

-- ================================================================
-- MATERIAL ROW
-- ================================================================

local function CreateDetailRow(parent)

    local row = CreateFrame(
        "Frame",
        nil,
        parent,
        "BackdropTemplate"
    )

    row:SetHeight(18)

    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8"
    })

    row:SetBackdropColor(
        0.09, 0.09, 0.11, 1
    )

    row.Name = Text(row)

    row.Name:SetPoint(
        "LEFT",
        row,
        "LEFT",
        5,
        0
    )

    row.Name:SetWordWrap(false)

    row.Value = Text(row)

    row.Value:SetPoint(
        "RIGHT",
        row,
        "RIGHT",
        -5,
        0
    )

    row.Value:SetJustifyH("RIGHT")

    row:Hide()

    return row
end

-- ================================================================
-- CREATE UI
-- ================================================================

-- ================================================================
-- NC_SMART_SUBMISSION_3B
-- ================================================================

local function SubmissionNative(form, result)

    if InCombatLockdown()
        or not form
        or not form.order
        or not form.transaction
        or not result
        or result.ready ~= true
        or result.isTest
        or result.state ~= "READY"
        or form.pendingOrderPlacement
        or form.committed
        or form.order.orderID ~= nil
        or form.order.orderType
            ~= Enum.CraftingOrderType.Personal then

        return nil

    end

    local b =
        form.PaymentContainer
        and form.PaymentContainer.ListOrderButton

    if not b
        or not b:IsVisible()
        or not b:IsEnabled()
        or type(b.Click) ~= "function"
        or (
            b.IsProtected
            and b:IsProtected()
        ) then

        return nil

    end

    return b

end

-- ================================================================
-- FINAL VALIDATION BEFORE SUBMISSION
-- ================================================================

-- ================================================================
-- NC_SMART_FIX_QUALITY
-- ================================================================

local function CanFixMinimumQuality(form, result)

    if InCombatLockdown()
        or not form
        or not form.order
        or not form.transaction
        or not result
        or result.isTest
        or result.ready
        or result.quality
        or not result.crafter
        or not result.commission
        or result.title == "SELECT YOUR SPARK"
        or form.pendingOrderPlacement
        or form.committed
        or form.order.orderType
            ~= Enum.CraftingOrderType.Personal then

        return false

    end

    if type(AP.GetExpectedQuality) ~= "function"
        or type(AP.ApplyMinimumQuality) ~= "function" then

        return false

    end

    local entry = Safe(
        NC.GetCatalogEntry,
        form.order.spellID
    )

    if not entry then

        return false

    end

    local expected = Safe(
        AP.GetExpectedQuality,
        form,
        entry
    )

    return expected ~= nil
        and expected ~= false

end

local function SubmitFromStatus(self, mouseButton)

    if mouseButton ~= "LeftButton"
        or not self:IsVisible()
        or not self.NCSubmitForm
        or InCombatLockdown() then

        return

    end

    local f = S.GetCurrentForm()

    -- Prevent submission of a different or outdated recipe.

    if not f
        or f ~= self.NCSubmitForm
        or f.order ~= self.NCSubmitOrder
        or f.transaction ~= self.NCSubmitTransaction
        or f.order.spellID ~= self.NCSubmitRecipe
        or f.recraftGUID ~= self.NCSubmitRecraft then

        AP.Refresh()

        return

    end

    -- Fix commission without submitting the order.

    if self.NCFixCommission then

        if type(NC.FixOrderCommission) == "function" then

            self.NCLastCorrection = GetTime()

            NC.FixOrderCommission(f)

        end

        AP.Refresh()

        return

    end

    -- Fix minimum quality without placing the order.

    if self.NCFixMinimumQuality then

        local result = Safe(AP.Evaluate)

        if CanFixMinimumQuality(f, result) then

            self.NCLastCorrection = GetTime()

            pcall(AP.ApplyMinimumQuality)

        end

        AP.Refresh()

        return

    end

    -- Prevent an accidental submission immediately after a fix.

    if self.NCLastCorrection
        and GetTime() - self.NCLastCorrection < 0.7 then

        return

    end

    -- Revalidate every Order Protection check.

    local b = SubmissionNative(
        f,
        Safe(AP.Evaluate)
    )

    if not b then

        AP.Refresh()

        return

    end

    -- Preserve Blizzard confirmation dialogs.

    if StaticPopup_Visible
        and StaticPopup_Visible(
            "GENERIC_CONFIRMATION"
        ) then

        return

    end

    -- Protect against accidental double-clicks.

    local now = GetTime()

    if self.NCLastSubmit
        and now - self.NCLastSubmit < 2 then

        return

    end

    self.NCLastSubmit = now

    GameTooltip:Hide()

    -- Use the native Blizzard order button.
    -- Never call the placement API directly.

    local ok = pcall(
        b.Click,
        b,
        "LeftButton"
    )

    if not ok then

        Print(
            "Use Blizzard's Place Order button."
        )

    end

    AP.Refresh()

end

local function CreateElements(panel)

    if panelData and panelData.panel == panel then
        return panelData
    end

    local data = {
        panel = panel,
        rows = {}
    }

    data.heading = Text(panel, "GameFontNormalSmall")

    data.heading:SetText(
        GOLD .. "MATERIAL DETAILS" .. RESET
    )

    Anchor(
        data.heading,
        panel,
        PADDING,
        DETAILS_TOP
    )

    for i = 1, MAX_VISIBLE_ISSUES do
        data.rows[i] = CreateDetailRow(panel)
    end

    data.note = Text(panel)
    data.note:SetWordWrap(false)

    -- FINAL ORDER STATUS

    data.ready = CreateFrame(
        "Button",
        nil,
        panel,
        "BackdropTemplate"
    )

    data.ready:SetHeight(42)

    Backdrop(data.ready)

    data.ready.Title = Text(
        data.ready,
        "GameFontNormal"
    )

    data.ready.Title:SetPoint(
        "TOP",
        data.ready,
        "TOP",
        0,
        -7
    )

    data.ready.Title:SetJustifyH("CENTER")

    data.ready.Description = Text(data.ready)

    data.ready.Description:SetPoint(
        "TOP",
        data.ready,
        "TOP",
        0,
        -23
    )

    data.ready.Description:SetJustifyH("CENTER")

    data.ready.Description:SetTextColor(
        0.8, 0.8, 0.8
    )

    data.ready:EnableMouse(true)

    data.ready:RegisterForClicks(
        "LeftButtonUp"
    )

    data.ready:SetScript(
        "OnClick",
        SubmitFromStatus
    )

    data.ready:SetScript(
        "OnEnter",
        ShowDetailsTooltip
    )

    data.ready:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- ACTION BUTTON SEPARATOR

    data.separator = panel:CreateTexture(
        nil,
        "ARTWORK"
    )

    data.separator:SetHeight(1)

    data.separator:SetColorTexture(
        0.40, 0.33, 0.10, 1
    )

    panelData = data

    return data
end

-- ================================================================
-- DYNAMIC MATERIAL DETAILS
-- ================================================================

local function UpdateDetails(data, result)

    local panel = data.panel

    local width = panel:GetWidth() - PADDING * 2

    local y = DETAILS_TOP + 18

    local count = #result.issues

    local visible = math.min(
        count,
        MAX_VISIBLE_ISSUES
    )

    data.heading:Show()

    for i, row in ipairs(data.rows) do

        local issue = result.issues[i]

        if issue then

            SetWidthIfChanged(row, width)

            Anchor(row, panel, PADDING, y)

            SetWidthIfChanged(row.Name, width - 112)
            SetWidthIfChanged(row.Value, 100)

            SetTextIfChanged(row.Name, issue.name)

            SetTextIfChanged(row.Value, 
                issue.color .. issue.detail .. RESET
            )

            row:Show()

            y = y + 21

        else

            row:Hide()
        end
    end

    SetWidthIfChanged(data.note, width)

    if count == 0 then

        SetTextIfChanged(data.note, 

            result.unknown

            and ORANGE ..
                "Material verification incomplete." ..
                RESET

            or GREEN ..
                "All required materials provided." ..
                RESET
        )

        Anchor(data.note, panel, PADDING, y)

        data.note:Show()

        y = y + 19

    elseif count > visible then

        SetTextIfChanged(data.note, 

            GRAY ..
            "+" ..
            (count - visible) ..
            " more - hover over order status" ..
            RESET
        )

        Anchor(data.note, panel, PADDING, y)

        data.note:Show()

        y = y + 19

    else

        data.note:Hide()
    end

    return y + 4
end

-- ================================================================
-- FINAL ORDER STATUS
-- ================================================================

local function UpdateReadyStatus(data, result, y)

    local panel = data.panel
    local ready = data.ready

    local style =
        colors[result.state]
        or colors.NOT_READY

    SetWidthIfChanged(ready, 
        panel:GetWidth() - PADDING * 2
    )

    Anchor(ready, panel, PADDING, y)

    local r,g,b,alpha =
        ready:GetBackdropColor()

    if not r
        or math.abs(r-style.bg[1]) > 0.001
        or math.abs(g-style.bg[2]) > 0.001
        or math.abs(b-style.bg[3]) > 0.001
        or math.abs(alpha-1) > 0.001 then

        ready:SetBackdropColor(

            style.bg[1],

            style.bg[2],

            style.bg[3],

            1

        )

    end

    -- NEWCRAFT STABLE STATUS BORDER

    ready:SetBackdropBorderColor(0, 0, 0, 0)

    if not ready.NCStableBorder then

        local edges = {}

        for _, side in ipairs({
            "TOP",
            "BOTTOM",
            "LEFT",
            "RIGHT"
        }) do

            local line = ready:CreateTexture(
                nil,
                "OVERLAY",
                nil,
                7
            )

            edges[side] = line

        end

        ready.NCStableBorder = edges

        edges.TOP:SetPoint(
            "TOPLEFT",
            ready,
            "TOPLEFT"
        )

        edges.TOP:SetPoint(
            "TOPRIGHT",
            ready,
            "TOPRIGHT"
        )

        edges.BOTTOM:SetPoint(
            "BOTTOMLEFT",
            ready,
            "BOTTOMLEFT"
        )

        edges.BOTTOM:SetPoint(
            "BOTTOMRIGHT",
            ready,
            "BOTTOMRIGHT"
        )

        edges.LEFT:SetPoint(
            "TOPLEFT",
            ready,
            "TOPLEFT"
        )

        edges.LEFT:SetPoint(
            "BOTTOMLEFT",
            ready,
            "BOTTOMLEFT"
        )

        edges.RIGHT:SetPoint(
            "TOPRIGHT",
            ready,
            "TOPRIGHT"
        )

        edges.RIGHT:SetPoint(
            "BOTTOMRIGHT",
            ready,
            "BOTTOMRIGHT"
        )

    end

    local edges = ready.NCStableBorder

    local thickness = 2

    edges.TOP:SetHeight(thickness)
    edges.BOTTOM:SetHeight(thickness)

    edges.LEFT:SetWidth(thickness)
    edges.RIGHT:SetWidth(thickness)

    for _, line in pairs(edges) do

        line:SetColorTexture(
            style.border[1],
            style.border[2],
            style.border[3],
            1
        )

        line:Show()

    end

    local title = result.title

    local description =
        result.description

    local f = S.GetCurrentForm()

    ready.NCSubmitForm = nil

    ready.NCFixCommission = false
    ready.NCFixMinimumQuality = false

    local native = SubmissionNative(f, result)

    local fixAmount

    if not native
        and not result.isTest
        and type(NC.GetFixableCommission) == "function" then

        fixAmount = NC.GetFixableCommission(f)

    end

    local fixQuality = false

    if not native and not fixAmount then

        fixQuality = CanFixMinimumQuality(
            f,
            result
        )

    end

    if native or fixAmount or fixQuality then

        ready.NCFixCommission =
            fixAmount ~= nil

        ready.NCFixMinimumQuality =
            fixQuality == true

        ready.NCSubmitForm = f

        ready.NCSubmitOrder =
            f.order

        ready.NCSubmitTransaction =
            f.transaction

        ready.NCSubmitRecipe =
            f.order.spellID

        ready.NCSubmitRecraft =
            f.recraftGUID

        if fixAmount then

            title = "FIX COMMISSION"

            description =
                "Click to correct commission to " ..
                string.format(
                    "%.0f G",
                    fixAmount / 10000
                ) ..
                "."

        elseif fixQuality then

            title = "FIX MINIMUM QUALITY"

            description =
                "Click to apply the required minimum quality."

        else

            title = "PLACE ORDER"

            description =
                "Click to submit your crafting order."

        end
    end

    SetTextIfChanged(

        ready.Title,

        style.text .. title .. RESET

    )

    SetTextIfChanged(

        ready.Description,

        description

    )

    ready:Show()

    return y + 50
end

-- ================================================================
-- DYNAMIC PANEL HEIGHT
-- ================================================================

local function ApplyLayout(data, y, result)

    local panel = data.panel
    local order = panel.OrderButton
    local track = _G.NewCraftShoppingTrackButton

    if not order then
        return
    end

    -- Merge the Spark status and action.

    local merged =
        result.title == "SELECT YOUR SPARK"
        and not order:IsEnabled()
        and NC.CanMergeSpark
        and NC.CanMergeSpark()

    -- Visibility is managed by Smart Order Journey.

    -- Action separator.

    data.separator:ClearAllPoints()

    data.separator:SetPoint(
        "TOPLEFT",
        panel,
        "TOPLEFT",
        PADDING,
        -y
    )

    data.separator:SetPoint(
        "TOPRIGHT",
        panel,
        "TOPRIGHT",
        -PADDING,
        -y
    )

    data.separator:Show()

    y = y + 8

    -- ============================================================
    -- SMART ORDER JOURNEY
    -- ============================================================

    if NC.LayoutOrderJourney then

        local ok, nextY = pcall(

            NC.LayoutOrderJourney,

            data,

            y,

            result,

            merged,

            PADDING,

            BUTTON_HEIGHT,

            BUTTON_GAP

        )

        if ok and type(nextY) == "number" then

            local height

            if nextY > y then

                height =
                    nextY - BUTTON_GAP + PADDING

            else

                height =
                    y - 8 + PADDING

            end

            if panel.Footer then

                panel.Footer:Hide()

            end

            if math.abs(
                panel:GetHeight() - height
            ) > 0.1 then

                panel:SetHeight(height)

            end

            panel.NCJourneyError = nil

            return

        end

        if not ok
            and panel.NCJourneyError ~= nextY then

            panel.NCJourneyError = nextY

            print(
                "[NewCraft+] Order Journey: "
                .. tostring(nextY)
            )

        end

        -- Fall back to the previous working layout.

        if NC.ClearOrderJourney then

            NC.ClearOrderJourney(panel)

        end

        if S.RefreshTrackButton then

            pcall(S.RefreshTrackButton)

        end

    end

    order:SetShown(not merged)

    -- Dynamic button placement.

    local function PlaceButton(button)

        button:ClearAllPoints()

        button:SetHeight(BUTTON_HEIGHT)

        button:SetPoint(
            "TOPLEFT",
            panel,
            "TOPLEFT",
            PADDING,
            -y
        )

        button:SetPoint(
            "TOPRIGHT",
            panel,
            "TOPRIGHT",
            -PADDING,
            -y
        )

        y = y + BUTTON_HEIGHT + BUTTON_GAP

    end

    -- Personal order action.

    if not merged then

        PlaceButton(order)

    end

    -- Integrated order recovery.

    if NC.LayoutOrderRecovery then

        y = NC.LayoutOrderRecovery(
            panel,
            y,
            PADDING,
            BUTTON_HEIGHT,
            BUTTON_GAP
        )

    end

    -- Shopping list.

    if track and track:IsShown() then

        PlaceButton(track)

    end

    if panel.Footer then

        panel.Footer:Hide()

    end

    -- Dynamic height without cumulative offsets.

    local height =
        y - BUTTON_GAP + PADDING

    if math.abs(
        panel:GetHeight() - height
    ) > 0.1 then

        panel:SetHeight(height)

    end

end
-- ================================================================
-- PREPARE BUTTON INTEGRATION
-- ================================================================

local function InstallPrepareHook(panel)

    local button = panel.OrderButton

    if not button
        or button.NewCraftAdvancedHooked then

        return
    end

    button:HookScript("OnClick", function()

        AP.ApplyMinimumQuality()

        if AP.Refresh then
            AP.Refresh()
        end
    end)

    button.NewCraftAdvancedHooked = true
end

-- ================================================================
-- LEGACY COMPACT COMPATIBILITY
-- ================================================================

function AP.IsExpanded()
    return false
end

function AP.SetExpanded()
    AP.Refresh()
end

-- ================================================================
-- REFRESH
-- ================================================================

function AP.Refresh()

    local panel = _G.NewCraftOrderPlusPanel

    if not panel or not panel:IsVisible() then
        return
    end

    local result = AP.Evaluate()

    if NC.UpdateCraftProgress then

        NC.UpdateCraftProgress(panel,result)

    end

    HideCoreChecks(panel)

    if not result then

        if NC.ClearOrderJourney then

            NC.ClearOrderJourney(panel)

        end

        if panelData and panelData.panel == panel then

            panelData.heading:Hide()
            panelData.note:Hide()
            panelData.ready:Hide()
            panelData.separator:Hide()

            for _, row in ipairs(panelData.rows) do
                row:Hide()
            end

            panelData.layoutSignature = nil
        end

        return
    end

    local data = CreateElements(panel)

    InstallPrepareHook(panel)

    local y = UpdateDetails(data, result)

    y = UpdateReadyStatus(data, result, y)

    ApplyLayout(data, y, result)
end

-- ================================================================
-- AUTOMATIC SHOPPING CLEANUP
-- ================================================================

local function CapturePlacement(info)
    pendingPlacement = nil

    if type(info) ~= "table" then
        return
    end

    if info.orderType ~= Enum.CraftingOrderType.Personal then
        return
    end

    local form = S.GetCurrentForm()
    local recipe = S.GetQueuedForForm(form)

    if not S.MatchesForm(recipe, form) then
        return
    end

    -- NC_RC3_QUEUE_RECIPIENT_GUARD

    local entry, isTest =
        NC.GetCatalogEntry(
            recipe.recipeID
        )

    local target =
        NameKey(info.orderTarget)

    local expected =
        entry and NameKey(entry.crafter)

    -- Only remove a queued recipe after a genuine
    -- NewCraft order to the configured recipient.

    if not entry
        or isTest
        or not target
        or not expected
        or target ~= expected then

        return

    end

    if not info.skillLineAbilityID
        or info.skillLineAbilityID ~= form.order.skillLineAbilityID then

        return
    end

    if recipe.isRecraft then

        if not info.recraftItem
            or info.recraftItem ~= recipe.recraftGUID then

            return
        end

    elseif info.recraftItem then

        return

    end

    pendingPlacement = {
        recipe = recipe,
        time = GetTime()
    }
end

local function OnPlacementResponse(result)

    local placement = pendingPlacement

    pendingPlacement = nil

    if not placement then
        return
    end

    if GetTime() - placement.time > 60 then
        return
    end

    if result ~= Enum.CraftingOrderResult.Ok then
        return
    end

    if not S.RemoveQueuedRecipe(placement.recipe, true) then
        return
    end

    Print(
        GREEN ..
        "Order placed successfully." ..
        RESET ..
        " Recipe removed from shopping queue."
    )
end

local function InstallPlacementHook()

    if placementHooked then
        return
    end

    if not C_CraftingOrders
        or type(C_CraftingOrders.PlaceNewOrder) ~= "function" then

        return
    end

    hooksecurefunc(
        C_CraftingOrders,
        "PlaceNewOrder",
        function(info)
            pcall(CapturePlacement, info)
        end
    )

    placementHooked = true
end

-- ================================================================
-- DIAGNOSTICS
-- ================================================================

SLASH_NEWCRAFTPROTECTION1 = "/ncprotect"

SlashCmdList.NEWCRAFTPROTECTION = function()

    local result = AP.Evaluate()

    if not result then

        Print("Open a supported Crafting Order first.")

        return
    end

    Print("Status: " .. result.title)

    Print(
        "Crafter: " ..
        (result.crafter and "OK" or "Incorrect")
    )

    Print(
        "Commission: " ..
        (result.commission and "OK" or "Incorrect")
    )

    Print(
        "Minimum quality: " ..
        (result.quality and "OK" or "Incorrect")
    )

    Print("Missing material checks: " .. result.missing)
    Print("Low quality slots: " .. result.lowQuality)

    for _, issue in ipairs(result.issues) do

        Print(
            issue.color ..
            issue.name ..
            " - " ..
            issue.detail ..
            RESET
        )
    end
end

-- ================================================================
-- EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:RegisterEvent(
    "CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE"
)

events:SetScript("OnEvent", function(_, event, ...)

    if event == "PLAYER_LOGIN" then

        InstallPlacementHook()

        C_Timer.NewTicker(
            0.5,
            AP.Refresh
        )

    elseif event == "CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE" then

        OnPlacementResponse(...)
    end
end)