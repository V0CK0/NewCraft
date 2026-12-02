local ADDON_NAME, NC = ...

local S = NC.Shopping

if not S or not S.GetQueuedForForm then
    return
end

-- ================================================================
-- NEWCRAFT+
-- PHASE 2C - SMART ORDER RECOVERY
-- ================================================================

local GOLD = "|cFFF1C40F"
local RESET = "|r"

local session
local dock

local hooked = setmetatable(
    {},
    { __mode = "k" }
)

-- ================================================================
-- HELPERS
-- ================================================================

local function Print(text)
    print(
        GOLD ..
        "[NewCraft+] " ..
        RESET ..
        text
    )
end

local function Read(object, method, ...)

    if not object
        or type(object[method]) ~= "function" then

        return

    end

    local ok, value = pcall(
        object[method],
        object,
        ...
    )

    if ok and not (
        issecretvalue
        and issecretvalue(value)
    ) then

        return value

    end
end

local function Try(object, method, ...)

    if not object
        or type(object[method]) ~= "function" then

        return false

    end

    return pcall(
        object[method],
        object,
        ...
    )

end

local function Num(v)

    if issecretvalue
        and issecretvalue(v) then

        return

    end

    if type(v) == "number"
        and v >= 0
        and v < math.huge
        and v == math.floor(v) then

        return v

    end

end

local function Str(v)

    if issecretvalue
        and issecretvalue(v) then

        return

    end

    if type(v) == "string" then

        return v

    end

end

-- ================================================================
-- CUSTOMER NOTE
-- ================================================================

local function NoteBox(f)

    local note =
        f.PaymentContainer
        and f.PaymentContainer.NoteEditBox

    if note and note:IsShown() then

        return note.ScrollingEditBox

    end

end

-- ================================================================
-- CAPTURE CURRENT ORDER SETUP
-- ================================================================

-- ================================================================
-- EXACT OPTIONAL REAGENT VERIFICATION
-- ================================================================

local function ReadOptional(f)

    local raw = Read(
        f.transaction,
        "CreateOptionalCraftingReagentInfoTbl"
    )

    if type(raw) ~= "table" then

        return nil

    end

    local out = {}

    for _, v in pairs(raw) do

        if type(v) ~= "table" then

            return nil

        end

        local id =
            Num(v.itemID)
            or (
                type(v.reagent) == "table"
                and Num(v.reagent.itemID)
            )

        local qty = Num(v.quantity)

        if not id
            or id == 0
            or not qty
            or qty == 0 then

            return nil

        end

        local slot =
            Num(v.dataSlotIndex)

        if v.dataSlotIndex ~= nil
            and slot == nil then

            return nil

        end

        out[#out + 1] = {

            itemID = id,

            quantity = qty,

            dataSlotIndex = slot

        }

    end

    return out

end

local function SameOptional(saved, actual)

    if type(saved) ~= "table"
        or type(actual) ~= "table"
        or #saved ~= #actual then

        return false

    end

    local used = {}

    -- Match exact slots first.
    -- Older drafts may not contain slot information.

    for pass = 1, 2 do

        for _, v in ipairs(saved) do

            if type(v) ~= "table"
                or not Num(v.itemID)
                or not Num(v.quantity)
                or v.quantity == 0 then

                return false

            end

            local exact =
                v.dataSlotIndex ~= nil

            if exact == (pass == 1) then

                local found

                for i, a in ipairs(actual) do

                    if not used[i]
                        and a.itemID == v.itemID
                        and a.quantity == v.quantity
                        and (
                            not exact
                            or a.dataSlotIndex
                                == v.dataSlotIndex
                        ) then

                        found = i

                        break

                    end

                end

                if not found then

                    return false

                end

                used[found] = true

            end

        end

    end

    return true

end

local function Snapshot(f)

    if not f
        or not f.order
        or f.committed
        or f.pendingOrderPlacement
        or f.order.orderType
            ~= Enum.CraftingOrderType.Personal then

        return

    end

    local recipient = Str(
        Read(
            f.OrderRecipientTarget,
            "GetText"
        )
    )

    local money =
        f.PaymentContainer
        and f.PaymentContainer.TipMoneyInputFrame

    local commission = Num(
        Read(money, "GetAmount")
    )

    if not recipient
        or not recipient:find("%S")
        or commission == nil then

        return

    end

    local quality = Num(
        f.order.minQuality
    )

    local ids = f.minQualityIDs

    if not ids
        or not quality
        or quality < 1
        or quality > #ids then

        quality = nil

    end

    local reagents = ReadOptional(f)

    if reagents == nil then

        return nil

    end
    return {

        recipient = recipient,

        commission = commission,

        duration = Num(f.duration),

        quality = quality,

        qualityID =
            quality and Num(ids[quality]),

        note = Str(
            Read(
                NoteBox(f),
                "GetInputText"
            )
        ),

        optional = reagents,

        savedAt = GetServerTime()

    }

end

-- ================================================================
-- SAVE RECIPE DRAFT
-- ================================================================

local function Save(f, recipe)

    local draft = Snapshot(f)

    if not draft then
        return false
    end

    recipe.recovery2C = draft

    return true

end

local function Flush()

    local s = session

    if s
        and not s.locked
        and s.form.order == s.order
        and s.form.transaction == s.transaction
        and S.MatchesForm(s.recipe, s.form) then

        Save(s.form, s.recipe)

    end

end

-- ================================================================
-- CURRENT TRACKED ORDER
-- ================================================================

local function Current()

    if InCombatLockdown() then
        return
    end

    local f = S.GetCurrentForm()

    if not f
        or f.pendingOrderPlacement then

        return

    end

    local recipe = S.GetQueuedForForm(f)

    if not recipe then
        return
    end

    return f, recipe

end

-- ================================================================
-- SESSION PROTECTION
-- ================================================================

local function Bind(f, recipe)

    if not session
        or session.form ~= f
        or session.order ~= f.order
        or session.transaction ~= f.transaction
        or session.recipe ~= recipe then

        session = {

            form = f,

            order = f.order,

            transaction = f.transaction,

            recipe = recipe,

            locked =
                type(recipe.recovery2C) == "table"

        }

    end

    return session

end

-- ================================================================
-- MANUAL SAVE
-- ================================================================

local function SaveCurrent()

    local f, recipe = Current()

    if not f then

        Print("Track this recipe first.")

        return

    end

    local s = Bind(f, recipe)

    if Save(f, recipe) then

        s.locked = false
        s.restored = false

        Print("Order setup saved.")

    else

        Print(
            "Select a personal crafter and enter a valid commission first."
        )

    end

end

-- ================================================================
-- RESTORE SAVED ORDER
-- ================================================================

local function FinishRecovery(s)

    if not s
        or not s.restored
        or not s.locked then

        return false

    end

    local f, recipe = Current()

    if f ~= s.form
        or recipe ~= s.recipe
        or f.order ~= s.order
        or f.transaction ~= s.transaction then

        return false

    end

    local d = recipe.recovery2C

    local a = Snapshot(f)

    if not a
        or type(d) ~= "table" then

        return false

    end

    -- Verify the restored settings.

    if a.recipient ~= d.recipient
        or a.commission ~= d.commission
        or (
            d.duration ~= nil
            and a.duration ~= d.duration
        )
        or (
            d.note ~= nil
            and a.note ~= d.note
        ) then

        return false

    end

    -- Verify minimum quality.

    if d.quality ~= nil then

        if d.quality == 1 then

            if a.quality ~= 1 then

                return false

            end

        elseif d.qualityID ~= nil then

            if a.quality == nil
                or a.qualityID ~= d.qualityID then

                return false

            end

        elseif a.quality ~= d.quality then

            return false

        end

    end

    -- Verify actual allocated optional reagents.

    if not SameOptional(
        d.optional,
        a.optional
    ) then

        return false

    end

    -- All saved settings verified.

    recipe.recovery2C = a

    s.locked = false

    Print(
        "Saved order settings and reagents verified."
    )

    return true

end

local function Restore()

    local f, recipe = Current()

    local d =
        recipe and recipe.recovery2C

    if not f
        or type(d) ~= "table" then

        Print("No saved setup for this recipe.")

        return

    end

    local s = Bind(f, recipe)

    s.locked = true

    local recipient = Str(d.recipient)

    local commission = Num(d.commission)

    if not recipient
        or not recipient:find("%S")
        or commission == nil then

        Print(
            "Invalid saved setup. Review the order manually."
        )

        return

    end

    -- PERSONAL ORDER

    local personal =
        Enum.CraftingOrderType.Personal

    if f.order.orderType ~= personal
        and not Try(
            f,
            "SetOrderRecipient",
            personal
        ) then

        Print("Could not select Personal Order.")

        return

    end

    if f.order.orderType ~= personal then

        Print("Select Personal Order manually.")

        return

    end

    local failures = {}

    local function Check(label, ok)

        if not ok then

            failures[#failures + 1] = label

        end

    end

    -- CRAFTER

    local r = f.OrderRecipientTarget

    Check(
        "crafter",
        Try(r, "SetText", recipient)
            and Read(r, "GetText") == recipient
    )

    Try(r, "ClearFocus")

    Try(r, "SetCursorPosition", 0)

    Try(
        f.OrderRecipientDropdown,
        "GenerateMenu"
    )

    -- ORDER DURATION

    local duration =
        Enum.CraftingOrderDuration

    if d.duration ~= nil then

        local valid =
            duration
            and (
                d.duration == duration.Short
                or d.duration == duration.Medium
                or d.duration == duration.Long
            )

        Check(
            "duration",

            valid
                and Try(
                    f,
                    "SetDuration",
                    d.duration
                )
                and f.duration == d.duration
        )

        Try(
            f.PaymentContainer
                and f.PaymentContainer.DurationDropdown,

            "GenerateMenu"
        )

    end

    -- MINIMUM QUALITY

    if d.quality then

        local index

        if f.minQualityIDs then

            if d.quality == 1 then

                index = 1

            elseif d.qualityID then

                for i, id in ipairs(
                    f.minQualityIDs
                ) do

                    if i > 1
                        and id == d.qualityID then

                        index = i

                        break

                    end

                end

            end

        end

        Check(
            "minimum quality",

            index
                and Try(
                    f,
                    "SetMinimumQualityIndex",
                    index
                )
                and f.order.minQuality == index
        )

        Try(
            f.MinimumQuality
                and f.MinimumQuality.Dropdown,

            "GenerateMenu"
        )

    end

    -- CUSTOMER NOTE

    if type(d.note) == "string" then

        local box = NoteBox(f)

        Check(
            "note",

            Try(box, "SetText", d.note)
                and Read(box, "GetInputText") == d.note
        )

    end

    -- COMMISSION

    local money =
        f.PaymentContainer
        and f.PaymentContainer.TipMoneyInputFrame

    Check(
        "commission",

        Try(money, "SetAmount", commission)
            and Read(money, "GetAmount") == commission
    )

    Try(f, "UpdateTotalPrice")

    Try(f, "UpdateListOrderButton")

    -- Restore only the exact saved Spark.

    local optional = d.optional or {}

    local actual = ReadOptional(f)

    if #failures == 0
        and actual
        and not SameOptional(d.optional, actual)
        and type(NC.RestoreSavedSpark) == "function" then

        NC.RestoreSavedSpark(
            f,
            optional
        )

    end

    -- Recheck the currently displayed recipe.

    local currentForm, currentRecipe = Current()

    if currentForm ~= f
        or currentRecipe ~= recipe then

        return

    end

    s = Bind(f, recipe)

    s.locked = true

    s.restored = true

    -- Finish immediately if everything matches.

    if FinishRecovery(s) then

        return

    end

    -- Otherwise preserve the original draft.

    if #failures > 0 then

        Print(
            "Review manually: "
            .. table.concat(failures, ", ")
        )

    end

    for _, v in ipairs(optional) do

        local name

        if C_Item
            and C_Item.GetItemNameByID then

            local ok, value = pcall(
                C_Item.GetItemNameByID,
                v.itemID
            )

            if ok then

                name = Str(value)

            end

        end

        Print(
            "Review reagent: "
            .. tostring(name or v.itemID)
            .. " x"
            .. tostring(v.quantity or "?")
        )

    end

    Print(
        "Review remaining settings or reagents before saving."
    )

end

-- ================================================================
-- PRESERVE DRAFT ON SHOPPING REFRESH
-- ================================================================

local track = S.TrackCurrentRecipe

S.TrackCurrentRecipe = function(...)

    local f = S.GetCurrentForm()

    local before =
        f and S.GetQueuedForForm(f)

    local old =
        before and before.recovery2C

    local previousSession = session

    if before
        and previousSession
        and previousSession.recipe == before then

        Flush()

        old = before.recovery2C

    end

    track(...)

    local after =
        f and S.GetQueuedForForm(f)

    if after then

        if old then

            after.recovery2C = old

        end

        if previousSession
            and previousSession.form == f
            and previousSession.order == f.order
            and previousSession.transaction
                == f.transaction
            and previousSession.recipe == before then

            previousSession.recipe = after

            session = previousSession

        else

            Bind(f, after)

        end

        Flush()

    end

end

-- ================================================================
-- NEWCRAFT BUTTON
-- ================================================================

local function Button(
    parent,
    text,
    x,
    action
)

    local b = CreateFrame(
        "Button",
        nil,
        parent,
        "BackdropTemplate"
    )

    b:SetSize(140, 25)

    b:SetPoint(
        "BOTTOMLEFT",
        x,
        7
    )

    b:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    b:SetBackdropColor(
        0.10, 0.10, 0.12, 1
    )

    b:SetBackdropBorderColor(
        0.94, 0.77, 0.06, 1
    )

    b.label = b:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )

    b.label:SetPoint("CENTER")

    b.label:SetText(text)

    b:SetScript(
        "OnClick",
        action
    )

    return b

end

-- ================================================================
-- ORDER RECOVERY PANEL
-- ================================================================

function NC.LayoutOrderRecovery(
    p,
    y,
    padding,
    height,
    gap
)

    local f, recipe = Current()

    local b = p.NCRecoveryAction

    local s

    if f and recipe then

        s = Bind(f, recipe)

    end

    -- Only show recovery when an action is required.

    if not s
        or not s.locked
        or type(recipe.recovery2C) ~= "table" then

        if b then

            b:Hide()

        end

        return y

    end

    -- Create one integrated contextual action.

    if not b then

        b = Button(

            p,

            "Restore Order",

            0,

            function()

                local form, current = Current()

                if not form or not current then

                    return

                end

                local active = Bind(form, current)

                if not active.locked then

                    return

                end

                if active.restored then

                    SaveCurrent()

                else

                    Restore()

                end

            end

        )

        p.NCRecoveryAction = b

        b.label:SetFontObject(
            GameFontNormal
        )

        b:SetScript(
            "OnEnter",

            function(self)

                GameTooltip:SetOwner(
                    self,
                    "ANCHOR_RIGHT"
                )

                if self.NCReview then

                    GameTooltip:SetText(
                        "Review required reagents"
                    )

                    GameTooltip:AddLine(
                        "Check saved reagents and settings before saving.",
                        1, 1, 1, true
                    )

                else

                    GameTooltip:SetText(
                        "Restore Order"
                    )

                    GameTooltip:AddLine(
                        "Restore your saved order settings.",
                        1, 1, 1, true
                    )

                end

                GameTooltip:Show()

            end

        )

        b:SetScript(
            "OnLeave",

            function()

                GameTooltip:Hide()

            end

        )

    end

    -- Contextual label.

    b.NCReview = s.restored == true

    local label =
        b.NCReview

        and "Save Reviewed Setup"

        or "Restore Order"

    if b.label:GetText() ~= label then

        b.label:SetText(label)

    end

    if b.NCReview then

        b.label:SetTextColor(
            1, 0.65, 0.20
        )

    else

        b.label:SetTextColor(
            0.94, 0.77, 0.06
        )

    end

    -- Integrated panel position.

    b:ClearAllPoints()

    b:SetHeight(height)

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

    b:Show()

    return y + height + gap

end
-- ================================================================
-- LIVE ORDER SAVING
-- ================================================================

local function Tick()

    if InCombatLockdown() then
        return
    end

    local f, recipe = Current()

    if not f then

        session = nil

        if dock then
            dock:Hide()
        end

        return

    end

    if not hooked[f] then

        hooked[f] = true

        f:HookScript(
            "OnHide",
            function()

                Flush()

                session = nil

                if dock then
                    dock:Hide()
                end

            end
        )

        if type(f.Init) == "function" then

            hooksecurefunc(
                f,
                "Init",
                function()

                    session = nil

                end
            )

        end

        if type(f.SetRecraftItemGUID)
            == "function" then

            hooksecurefunc(
                f,
                "SetRecraftItemGUID",
                function()

                    session = nil

                end
            )

        end

    end

    local s = Bind(f, recipe)

    FinishRecovery(s)

    Flush()

    -- Recovery is now rendered by the crafting panel layout.

end

local lastError

C_Timer.NewTicker(
    0.5,
    function()

        local ok, err = pcall(Tick)

        if not ok and err ~= lastError then

            lastError = err

            Print(
                "Recovery: "
                .. tostring(err)
            )

        end

    end
)

-- ================================================================
-- LOGOUT PROTECTION
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGOUT")

events:SetScript(
    "OnEvent",
    function()

        if not InCombatLockdown() then

            Flush()

        end

    end
)

-- ================================================================
-- DIAGNOSTIC COMMANDS
-- ================================================================

SLASH_NEWCRAFTRECOVERY1 = "/ncrecovery"

SlashCmdList.NEWCRAFTRECOVERY = function(message)

    local cmd = (message or "")
        :lower()
        :match("^%s*(.-)%s*$")

    if cmd == "save" then

        SaveCurrent()

    elseif cmd == "restore" then

        Restore()

    else

        local _, recipe = Current()

        local d =
            recipe and recipe.recovery2C

        Print(
            d
                and (
                    "Saved setup: "
                    .. d.recipient
                    .. " | "
                    .. S.FormatMoney(d.commission)
                )
                or "No saved setup for this recipe."
        )

        Print(
            "/ncrecovery save | /ncrecovery restore"
        )

    end

end