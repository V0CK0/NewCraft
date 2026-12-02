local _, NC = ...

local S = NC.Shopping
local AP = NC.AdvancedProtection

if not S or not AP then
    return
end

-- ================================================================
-- NEWCRAFT+
-- PHASE 3A - SMART ORDER JOURNEY
-- ================================================================

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, value = pcall(fn, ...)

    if ok and not (
        issecretvalue
        and issecretvalue(value)
    ) then

        return value

    end

end

-- ================================================================
-- LIVE MATERIAL STOCK
-- ================================================================

local function Stock(form)

    local plan = Safe(
        S.GetSlotPlan,
        form
    )

    if type(plan) ~= "table" then
        return false, false
    end

    local materials = {}

    for _, slot in ipairs(plan) do

        local selected = slot.selected

        if not slot.retained
            and slot.basic
            and selected
            and type(selected.itemID) == "number"
            and type(slot.required) == "number"
            and slot.required > 0 then

            local id = selected.itemID

            local m = materials[id]

            if not m then

                m = {

                    itemID = id,

                    quality = selected.quality,

                    required = 0

                }

                materials[id] = m

            end

            m.required =
                m.required + slot.required

            m.relevant =
                m.relevant
                or slot.complete == false
                or slot.lowQuality == true

        end

    end

    local buy = false
    local mail = false

    for _, m in pairs(materials) do

        if m.relevant
            and Safe(S.CanSearch, m) == true then

            local missing = Safe(
                S.GetMissing,
                m
            )

            local pending = Safe(
                S.GetPending,
                m
            )

            if type(missing) == "number"
                and missing > 0 then

                if type(pending) ~= "number" then

                    pending = 0

                end

                if missing > math.max(0, pending) then

                    buy = true

                elseif pending > 0 then

                    mail = true

                end

            end

        end

    end

    return buy, mail

end

-- ================================================================
-- SMART ACTION SELECTION
-- ================================================================

local function Choose(
    form,
    result,
    order,
    merged
)

    if form.pendingOrderPlacement
        or form.committed then

        return "sending"

    end

    if merged then

        return "spark"

    end

    if result.ready
        and not result.isTest then

        return "ready"

    end

    if result.isTest
        and result.ready then

        return "test"

    end

    -- Existing Prepare Personal Order or Fix Commission.

    if not result.crafter
        or not result.commission then

        if order:IsEnabled() then

            return "prepare"

        end

        return "track"

    end

    -- Minimum item quality.

    if not result.quality then

        local entry = Safe(
            NC.GetCatalogEntry,
            form.order.spellID
        )

        if entry and Safe(
            AP.GetExpectedQuality,
            form,
            entry
        ) then

            return "quality"

        end

        return "review"

    end

    -- Missing or incorrectly ranked reagents.

    if (result.missing or 0) > 0
        or (result.lowQuality or 0) > 0 then

        local buy, mail = Stock(form)

        if buy then

            return "shop"

        end

        if mail then

            return "mail"

        end

    end

    return "review"

end

-- ================================================================
-- RESET JOURNEY STATE
-- ================================================================

function NC.ClearOrderJourney(p)

    if not p then
        return
    end

    p.NCJourneyForm = nil

    if p.NCJourneyAction then

        p.NCJourneyAction:Hide()

    end

    if p.NCRecoveryAction then

        p.NCRecoveryAction:Hide()

    end

end

-- ================================================================
-- SUPPRESS DUPLICATE SHOPPING BUTTON
-- ================================================================

function NC.OrderJourneyHideTrack(form)

    local p = _G.NewCraftOrderPlusPanel

    return form
        and p
        and p:IsVisible()
        and p.NCJourneyForm == form
        and p.NCJourneyOrder == form.order
        and p.NCJourneyTransaction == form.transaction

end

-- ================================================================
-- CONTEXTUAL ACTION BUTTON
-- ================================================================

local function Button(p)

    if p.NCJourneyAction then

        return p.NCJourneyAction

    end

    local b = CreateFrame(

        "Button",

        nil,

        p,

        "BackdropTemplate"

    )

    local white =
        "Interface\\Buttons\\WHITE8X8"

    b:SetBackdrop({

        bgFile = white,

        edgeFile = white,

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

        "GameFontNormal"

    )

    b.Text:SetPoint("CENTER")

    b.Text:SetTextColor(
        0.94, 0.77, 0.06
    )

    -- ============================================================
    -- SAFE ACTION
    -- ============================================================

    b:SetScript("OnClick", function(self)

        if InCombatLockdown() then
            return
        end

        local f = S.GetCurrentForm()

        if not f
            or f ~= self.form
            or f.order ~= self.order
            or f.transaction ~= self.transaction
            or f.pendingOrderPlacement
            or f.committed then

            return

        end

        local r = AP.Evaluate()

        if not r then
            return
        end

        local merged =
            r.title == "SELECT YOUR SPARK"
            and NC.CanMergeSpark
            and NC.CanMergeSpark()
            and not p.OrderButton:IsEnabled()

        -- Revalidate before performing an action.

        if Choose(
            f,
            r,
            p.OrderButton,
            merged
        ) ~= self.mode then

            AP.Refresh()

            return

        end

        if self.mode == "shop"
            or self.mode == "track"
            or self.mode == "spark" then

            S.TrackCurrentRecipe()

        elseif self.mode == "quality" then

            AP.ApplyMinimumQuality()

        end

        AP.Refresh()

    end)

    -- ============================================================
    -- TOOLTIP
    -- ============================================================

    b:SetScript("OnEnter", function(self)

        GameTooltip:SetOwner(
            self,
            "ANCHOR_RIGHT"
        )

        GameTooltip:SetText(
            self.Text:GetText()
        )

        if self.mode == "shop"
            or self.mode == "track"
            or self.mode == "spark" then

            GameTooltip:AddLine(

                "Save the shopping list, then open the Auction House.",

                1, 1, 1, true

            )

        else

            GameTooltip:AddLine(

                "Apply the configured minimum item quality.",

                1, 1, 1, true

            )

        end

        GameTooltip:Show()

    end)

    b:SetScript("OnLeave", function(self)

        if GameTooltip:IsOwned(self) then

            GameTooltip:Hide()

        end

    end)

    p.NCJourneyAction = b

    return b

end

-- ================================================================
-- BUTTON POSITION
-- ================================================================

-- ================================================================
-- NC_RC3_STABLE_ACTION_POSITION
-- ================================================================

local function Position(
    b,
    p,
    y,
    padding,
    height
)

    local a,r,c,x1,y1
    local d,s,e,x2,y2

    if b:GetNumPoints() == 2 then

        a,r,c,x1,y1 =
            b:GetPoint(1)

        d,s,e,x2,y2 =
            b:GetPoint(2)

    end

    -- Reposition only when the actual anchors differ.

    if a ~= "TOPLEFT"
        or r ~= p
        or c ~= "TOPLEFT"
        or x1 ~= padding
        or y1 ~= -y
        or d ~= "TOPRIGHT"
        or s ~= p
        or e ~= "TOPRIGHT"
        or x2 ~= -padding
        or y2 ~= -y then

        b:ClearAllPoints()

        b:SetPoint(

            "TOPLEFT",

            p,

            "TOPLEFT",

            padding,

            -y

        )

        b:SetPoint(

            "TOPRIGHT",

            p,

            "TOPRIGHT",

            -padding,

            -y

        )

    end

    if math.abs(
        b:GetHeight() - height
    ) > 0.01 then

        b:SetHeight(height)

    end

    if not b:IsShown() then

        b:Show()

    end

end

-- ================================================================
-- SMART ORDER JOURNEY LAYOUT
-- ================================================================

function NC.LayoutOrderJourney(
    data,
    y,
    result,
    merged,
    padding,
    height,
    gap
)

    local p = data.panel

    local f = S.GetCurrentForm()

    if not f
        or not f.order
        or not f.transaction
        or InCombatLockdown() then

        NC.ClearOrderJourney(p)

        return nil

    end

    local order = p.OrderButton

    local track =
        _G.NewCraftShoppingTrackButton

    local mode = Choose(
        f,
        result,
        order,
        merged
    )

    p.NCJourneyForm = f

    p.NCJourneyOrder = f.order

    p.NCJourneyTransaction = f.transaction

    if track then

        track:Hide()

    end

    -- ============================================================
    -- PRIORITY: SAVED ORDER RECOVERY
    -- ============================================================

    if mode ~= "sending"
        and NC.LayoutOrderRecovery then

        local nextY = NC.LayoutOrderRecovery(

            p,

            y,

            padding,

            height,

            gap

        )

        if nextY and nextY > y then

            order:Hide()

            if p.NCJourneyAction then

                p.NCJourneyAction:Hide()

            end

            if mode ~= "spark" then

                return nextY

            end

            y = nextY

        end

    elseif p.NCRecoveryAction then

        p.NCRecoveryAction:Hide()

    end

    -- ============================================================
    -- STATUS BOX ALREADY PROVIDES THE CORRECTIVE ACTION
    -- ============================================================

    local status = data.ready

    if status
        and status.NCSubmitForm == f
        and status.NCSubmitOrder == f.order
        and status.NCSubmitTransaction == f.transaction
        and (
            (
                mode == "prepare"
                and status.NCFixCommission
            )
            or (
                mode == "quality"
                and status.NCFixMinimumQuality
            )
        ) then

        order:Hide()

        if track then

            track:Hide()

        end

        if p.NCJourneyAction then

            p.NCJourneyAction:Hide()

        end

        data.separator:Hide()

        return y

    end

    -- Allow shopping before a Spark is available.

    if mode == "spark" then

        order:Hide()

        local b = Button(p)

        b.form = f
        b.order = f.order
        b.transaction = f.transaction
        b.mode = "spark"

        local tracked =
            S.GetQueuedForForm
            and S.GetQueuedForForm(f)

        b.Text:SetText(
            tracked
            and "Refresh Shopping List"
            or "Track Materials"
        )

        Position(
            b,
            p,
            y,
            padding,
            height
        )

        return y + height + gap

    end

    -- ============================================================
    -- HIDE UNUSED ACTIONS
    -- ============================================================

    if mode ~= "prepare" then

        order:Hide()

    end

    if mode ~= "shop"
        and mode ~= "track"
        and mode ~= "quality" then

        if p.NCJourneyAction then

            p.NCJourneyAction:Hide()

        end

    end

    -- ============================================================
    -- EXISTING PREPARATION ACTION
    -- ============================================================

    if mode == "prepare" then

        Position(
            order,
            p,
            y,
            padding,
            height
        )

        return y + height + gap

    -- ============================================================
    -- SHOPPING OR QUALITY ACTION
    -- ============================================================

    elseif mode == "shop"
        or mode == "track"
        or mode == "quality" then

        local b = Button(p)

        b.form = f

        b.order = f.order

        b.transaction = f.transaction

        b.mode = mode

        b.Text:SetText(

            mode == "shop"

            and "Shop Missing Materials"

            or mode == "quality"

            and "Fix Minimum Quality"

            or "Track Materials"

        )

        Position(

            b,

            p,

            y,

            padding,

            height

        )

        return y + height + gap

    -- ============================================================
    -- MATERIALS AWAITING MAIL
    -- ============================================================

    elseif mode == "mail" then

        data.ready.Description:SetText(

            (result.lowQuality or 0) > 0

            and "Collect mail; replace low quality reagents."

            or "Collect purchased materials from mail."

        )

    -- ============================================================
    -- ORDER READY
    -- ============================================================

    elseif mode == "ready" then

        if not data.ready.NCSubmitForm then

            data.ready.Description:SetText(
                "Use Blizzard's Place Order button."
            )

        end

    end

    -- Spark already uses the clickable status box.
    -- Manual checks remain in the protection status.
    -- Never submit an order from this module.

    data.separator:Hide()

    return y

end