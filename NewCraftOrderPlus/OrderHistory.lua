local ADDON_NAME, NC = ...

local VERSION = NC.Config.Version

local GOLD, GREEN = "|cFFF1C40F", "|cFF55DD88"
local GRAY, ORANGE, RED, END = "|cFF999999", "|cFFFFB74D", "|cFFFF6666", "|r"

local H = {}
NC.OrderHistory = H

local pending, cancelPending, frame
local pageIndex, allCharacters = 1, false
local hookedPages, observedIDs = {}, {}
local placementHook, cancelHook = false, false
local lastSync
local Refresh

-- ================================================================
-- HELPERS
-- ================================================================

local function Secret(v)
    return issecretvalue and issecretvalue(v)
end

local function Safe(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end

    local ok, v = pcall(fn, ...)

    if ok and not Secret(v) then
        return v
    end
end

local function Num(v)
    if not Secret(v)
        and type(v) == "number"
        and v >= 0
        and v < math.huge then

        return v
    end
end

local function Print(s)
    print(
        GOLD ..
        "[NewCraft+] " ..
        END ..
        s
    )
end

-- ================================================================
-- SAVED VARIABLES
-- ================================================================

local function DB()

    NewCraftOrderPlusDB =
        NewCraftOrderPlusDB or {}

    local d =
        NewCraftOrderPlusDB.orderHistory90

    if type(d) ~= "table" then

        d = {
            serial = 0,
            records = {}
        }

        NewCraftOrderPlusDB.orderHistory90 = d
    end

    return d
end

-- ================================================================
-- CHARACTER IDENTIFICATION
-- ================================================================

local function Character()
    return UnitGUID("player")
end

local function NameKey(s)

    if Secret(s)
        or type(s) ~= "string"
        or s == "" then

        return nil
    end

    if not s:find("-", 1, true) then

        s = s .. "-" .. GetNormalizedRealmName()

    end

    return s:gsub("[%s']", ""):lower()
end

-- ================================================================
-- BLIZZARD ORDER ID
-- ================================================================

local function ID(v)

    if Secret(v) then
        return nil
    end

    if type(v) == "number"
        and v > 0
        and v <= 9007199254740991
        and v % 1 == 0 then

        return string.format("%.0f", v)
    end

    if type(v) == "string"
        and v:match("^%d+$") then

        return v
    end
end

-- ================================================================
-- MONEY AND TIME
-- ================================================================

local function Money(v)

    if v == nil then
        return "Unknown"
    end

    return NC.Shopping.FormatMoney(v)
end

local function OK(result)

    return not Secret(result)

        and result == Enum.CraftingOrderResult.Ok

end

local function Now()
    return GetServerTime()
end

local function OrderClock()

    return Num(

        Safe(C_CraftingOrders.GetCraftingOrderTime)

    ) or Now()

end

-- ================================================================
-- ORDER STATES
-- ================================================================

local function IsTerminal(s)

    return s == "Completed"
        or s == "Canceled"
        or s == "Rejected"
        or s == "Expired"

end

-- ================================================================
-- NC102_HISTORY_RESET
-- Remove terminal customer orders only.
-- Preserve native order identity protection.
-- ================================================================

local function ResetMatches(record, guid, allCharacters)

    return type(record) == "table"
        and IsTerminal(record.status)
        and (
            allCharacters == true
            or (
                guid
                and record.characterGUID == guid
            )
        )

end

local function AddResetOrderIDs(target, guid)

    local d = DB()

    local resetIDs = d.resetOrderIDs102

    if type(resetIDs) ~= "table" then
        return
    end

    local characterIDs = resetIDs[guid]

    if type(characterIDs) ~= "table" then
        return
    end

    for id in pairs(characterIDs) do

        target[id] = true

    end

end

function H.CountResettableHistory(guid, allCharacters)

    if allCharacters ~= true
        and not guid then

        return 0

    end

    local count = 0

    for _, record in ipairs(DB().records or {}) do

        if ResetMatches(
            record,
            guid,
            allCharacters
        ) then

            count = count + 1

        end

    end

    return count

end

function H.ResetTerminalHistory(guid, allCharacters)

    if allCharacters ~= true
        and not guid then

        return 0

    end

    local d = DB()

    if type(d.records) ~= "table" then
        return 0
    end

    if type(d.resetOrderIDs102) ~= "table" then

        d.resetOrderIDs102 = {}

    end

    local removed = 0

    for i = #d.records, 1, -1 do

        local record = d.records[i]

        if ResetMatches(
            record,
            guid,
            allCharacters
        ) then

            local nativeID = ID(record.orderID)

            local characterGUID =
                record.characterGUID

            -- Keep only the native ID needed to prevent
            -- old Blizzard orders matching future orders.

            if nativeID and characterGUID then

                local protected =
                    d.resetOrderIDs102

                if type(protected[characterGUID])
                    ~= "table" then

                    protected[characterGUID] = {}

                end

                protected[characterGUID][nativeID] =
                    true

            end

            table.remove(d.records, i)

            removed = removed + 1

        end

    end

    -- Preserve serial counter, active orders,
    -- notification settings and completion tracking.

    return removed

end

local function NativeStatus(s)

    local e = Enum.CraftingOrderState

    if Secret(s) or s == nil then
        return nil
    end

    if s == e.Fulfilled then
        return "Completed"
    end

    if s == e.Canceled then
        return "Canceled"
    end

    if s == e.Rejected then
        return "Rejected"
    end

    if s == e.Expired then
        return "Expired"
    end

    if s == e.Created then
        return "Pending"
    end

    if s == e.Claimed
        or s == e.Crafting
        or s == e.Recrafting
        or s == e.Fulfilling then

        return "In progress"
    end
end

local function DisplayStatus(r)

    if IsTerminal(r.status) then
        return r.status
    end

    if r.status == "Submitted"
        and not r.orderID then

        return r.expectedEnd
            and Now() >= r.expectedEnd
            and "Unverified"
            or "Submitted"
    end

    if (r.status == "Pending"
        or r.status == "In progress")
        and r.expectedEnd
        and Now() >= r.expectedEnd then

        return "Unverified"
    end

    return r.status
end

-- ================================================================
-- CAPTURE REAL BLIZZARD SUBMISSION
--
-- Prepare Personal Order does not create a history record.
-- ================================================================

-- ================================================================
-- NEWCRAFT+ | ORDER HISTORY ITEM ICONS
-- ================================================================

local function ValidHistoryIcon(value)

    if Secret(value) then
        return nil
    end

    if type(value) == "number" then

        if value > 0 and value ~= 134400 then
            return value
        end

    elseif type(value) == "string" then

        if value ~= "" then
            return value
        end

    end

end

local function HistoryIconFromItem(value)

    if Secret(value) then
        return nil
    end

    local itemID

    if type(value) == "string" then

        itemID =
            tonumber(value:match("item:(%d+)"))
            or tonumber(value)

    elseif type(value) == "number" then

        itemID = value

    end

    if not itemID or itemID <= 0 then
        return nil
    end

    return ValidHistoryIcon(

        Safe(

            C_Item and C_Item.GetItemIconByID,

            itemID

        )

    )

end

function H.GetHistoryItemIcon(record)

    if type(record) ~= "table" then
        return 134400
    end

    -- Completed item hyperlink.

    local icon =
        HistoryIconFromItem(record.itemLink)

    if icon then
        return icon
    end

    -- Item ID saved during order preparation.

    icon = HistoryIconFromItem(record.itemID)

    if icon then
        return icon
    end

    local recipeID = Num(record.recipeID)

    if recipeID then

        -- Catalog item data.

        local entry = Safe(
            NC.GetCatalogEntry,
            recipeID
        )

        if type(entry) == "table" then

            icon =
                HistoryIconFromItem(entry.itemID)
                or HistoryIconFromItem(entry.outputItemID)

            if icon then
                return icon
            end

        end

        -- Actual recipe output item.

        local T = C_TradeSkillUI

        if T then

            local schematic = Safe(

                T.GetRecipeSchematic,

                recipeID,

                record.recraft == true

            )

            if type(schematic) == "table" then

                icon = HistoryIconFromItem(
                    schematic.outputItemID
                )

                if icon then
                    return icon
                end

            end

            -- Try normal recipe for older recraft records.

            if record.recraft == true then

                schematic = Safe(

                    T.GetRecipeSchematic,

                    recipeID,

                    false

                )

                if type(schematic) == "table" then

                    icon = HistoryIconFromItem(
                        schematic.outputItemID
                    )

                    if icon then
                        return icon
                    end

                end

            end

            -- Additional output item data.

            local output = Safe(

                T.GetRecipeOutputItemData,

                recipeID

            )

            if type(output) == "table" then

                icon =

                    HistoryIconFromItem(output.itemID)

                    or HistoryIconFromItem(output.hyperlink)

                    or ValidHistoryIcon(output.icon)

                if icon then
                    return icon
                end

            end

        end

    end

    -- Preserve the original icon if item data is unavailable.

    return ValidHistoryIcon(record.icon)
        or 134400

end

local function Capture(info)

    pending = nil

    if Secret(info)
        or type(info) ~= "table" then

        return
    end

    local root =
        _G.ProfessionsCustomerOrdersFrame

    local form =
        root and root.Form

    if not form
        or not form:IsVisible()
        or not form.order
        or form.committed then

        return
    end

    -- Only personal orders.

    if info.orderType ~= Enum.CraftingOrderType.Personal
        or info.skillLineAbilityID ~=
            form.order.skillLineAbilityID then

        return
    end

    local recipeID =
        Num(form.order.spellID)

    local entry, isTest =
        NC.GetCatalogEntry(recipeID)

    local target =
        NameKey(info.orderTarget)

    local tip =
        Num(info.tipAmount)

    local guid =
        Character()

    -- Only genuine NewCraft catalog entries.
    -- Ignore local test recipes and other crafters.

    if not entry
        or isTest
        or not target
        or target ~= NameKey(entry.crafter)
        or not tip
        or not guid then

        return
    end

    local duration = ({
        [0] = 12,
        [1] = 24,
        [2] = 48
    })[info.orderDuration]

    if not duration then
        return
    end

    -- ============================================================
    -- CAPTURE PRICE AT SUBMISSION
    -- ============================================================

    local level, standard

    local recraft =
        form.order.isRecraft == true

    local pvp =
        NC.IsPvPRecipe(entry)

    if pvp then

        standard = Num(

            Safe(
                NC.GetStandardPrice,
                entry,
                recraft
            )

        )

    elseif type(entry.prices) == "table" then

        local state = Safe(

            NC.GetRecipePriceState,

            form,

            entry

        )

        if type(state) == "table"
            and state.verified == true then

            level = Num(state.level)

            standard =
                level and Num(entry.prices[level])

        end

    else

        standard = Num(

            Safe(
                NC.GetStandardPrice,
                entry,
                recraft
            )

        )
    end

    -- Remember previously observed Blizzard orders.
    -- Do not match the new submission to an older order.

    local baseline = {}

    AddResetOrderIDs(baseline, guid)

    -- COMPLETION PROTECTION 174
    -- Include persistent history, not just session cache.

    for _, old in ipairs(DB().records) do

        if old.characterGUID == guid then

            local oldID = ID(old.orderID)

            if oldID then

                baseline[oldID] = true

            end

        end

    end

    for id in pairs(observedIDs) do
        baseline[id] = true
    end

    local rows =
        Safe(C_CraftingOrders.GetMyOrders)

    if type(rows) == "table" then

        for _, o in ipairs(rows) do

            local id = ID(o.orderID)

            if id then
                baseline[id] = true
            end
        end
    end

    local icon = H.GetHistoryItemIcon({

        recipeID = recipeID,

        itemID = Num(form.order.itemID),

        recraft = recraft,

        icon = Safe(
            C_Spell and C_Spell.GetSpellTexture,
            recipeID
        )

    })

    -- Pending snapshot.
    -- Not saved until Blizzard confirms placement.

    local summaryPrice = Safe(
        NC.GetRecipePriceState,
        form,
        entry
    )

    local summaryBase

    if type(summaryPrice) == "table"
        and summaryPrice.verified == true then

        summaryBase =
            Num(summaryPrice.commission)

    end

    pending = {

        characterGUID = guid,

        character =
            UnitName("player") ..
            "-" ..
            GetNormalizedRealmName(),

        recipeID = recipeID,

        itemID = Num(form.order.itemID),

        abilityID = info.skillLineAbilityID,

        name =
            entry.name or ("Recipe " .. recipeID),

        crafter = entry.crafter,

        target = target,

        commission = tip,

        ncSummaryBase = summaryBase,

        ncSummaryFee = Num(form.depositCost),

        standard =
            standard
            and math.floor(standard * 10000),

        level = level,

        kind =
            pvp
            and (recraft and "PvP Recraft" or "PvP Craft")
            or (recraft and "Recraft" or "New Craft"),

        recraft = recraft,

        icon = icon,

        duration = duration,

        started = GetTime(),

        clock = OrderClock(),

        created = Now(),

        baseline = baseline,

        status = "Submitted"

    }
end

-- ================================================================
-- CONFIRMED ORDER PLACEMENT
-- ================================================================

local function Placement(result)

    local r = pending

    -- Consume the pending submission once.
    -- Prevent duplicate history entries.

    pending = nil

    if not r
        or not OK(result)
        or Character() ~= r.characterGUID
        or GetTime() - r.started > 60 then

        return
    end

    local d = DB()

    d.serial = d.serial + 1

    r.localID = d.serial

    r.expectedEnd =
        r.created + r.duration * 3600

    r.nativeEnd =
        r.clock + r.duration * 3600

    r.started, r.clock = nil, nil

    table.insert(
        d.records,
        1,
        r
    )

    if type(NC.ShowOrderSummary4) == "function" then

        local ok,err = pcall(
            NC.ShowOrderSummary4,
            r
        )

        if not ok then

            Print(
                "Order Summary: "
                .. tostring(err)
            )

        end

    end

    Print(
        GREEN ..
        "Order saved to history." ..
        END
    )

    if Refresh then
        Refresh()
    end
end

-- ================================================================
-- MATCH REAL BLIZZARD ORDER
--
-- Match only a unique order with the same:
-- recipe, recipient, commission, type and expiration.
-- ================================================================

local function Matches(r, o)

    local id =
        ID(o.orderID)

    local expiry =
        Num(o.expirationTime)

    return id

        and not (
            r.baseline and r.baseline[id]
        )

        and o.orderType ==
            Enum.CraftingOrderType.Personal

        and o.spellID == r.recipeID

        and o.skillLineAbilityID == r.abilityID

        and o.isRecraft == r.recraft

        and o.tipAmount == r.commission

        and NameKey(o.crafterName) == r.target

        and (
            not o.customerGuid
            or o.customerGuid == r.characterGUID
        )

        and expiry

        and math.abs(expiry - r.nativeEnd) <= 90

end

-- ================================================================
-- APPLY VERIFIED ORDER STATE
-- ================================================================

local function Apply(r, o)

    if IsTerminal(r.status) then
        return
    end

    r.lastSeen = Now()

    r.status =
        NativeStatus(o.orderState)
        or "Unverified"

    -- Only a Blizzard Fulfilled state confirms completion.

    if r.status == "Completed" then

        r.completedSeen = r.lastSeen

        if type(o.outputItemHyperlink) == "string"
            and not Secret(o.outputItemHyperlink) then

            r.itemLink = o.outputItemHyperlink

        end
    end
end

-- ================================================================
-- SYNCHRONIZE MY ORDERS
-- ================================================================

-- COMPLETION UI FIX 173

-- ================================================================
-- COMPLETION PROTECTION 174
-- Exact native Order ID only.
-- Never guess using commission or recipe similarity.
-- ================================================================

local function FindCompletion174(

    rows,
    guid,
    sender,
    id,
    recipe,
    ability,
    recraft,
    commission,
    expiry,
    customerGUID,
    sent,
    now

)

    id = ID(id)
    sender = NameKey(sender)

    if not guid or not sender or not id or id == "0" then

        return nil, "Invalid identity"

    end

    if customerGUID ~= "-"
        and customerGUID ~= guid then

        return nil, "Wrong customer"

    end

    if not Num(sent)
        or sent < now - 180
        or sent > now + 10 then

        return nil, "Stale or invalid completion"

    end

    if not Num(recipe)
        or not Num(ability)
        or not Num(commission)
        or not Num(expiry) then

        return nil, "Invalid order details"

    end

    local found

    for _, r in ipairs(rows) do

        if r.characterGUID == guid
            and ID(r.orderID) == id then

            if found then

                return nil, "Duplicate Order ID"

            end

            found = r

        end

    end

    if not found then

        return nil,

            "Unknown Order ID - waiting for native verification"

    end

    if IsTerminal(found.status) then

        return nil, "Order already terminal"

    end

    if not Num(found.created)
        or found.created > sent + 2 then

        return nil, "Order newer than completion"

    end

    if NameKey(found.crafter) ~= sender

        or NameKey(found.target) ~= sender

        or found.recipeID ~= recipe

        or found.abilityID ~= ability

        or found.recraft ~= recraft

        or found.commission ~= commission then

        return nil, "Order details mismatch"

    end

    return found, "Exact Order ID verified"

end

function H.ReceiveCrafterCompletion(

    sender,
    orderID,
    recipe,
    ability,
    recraft,
    commission,
    expiration,
    customerGUID,
    sentAt

)

    local record, reason = FindCompletion174(

        DB().records,

        Character(),

        sender,

        orderID,

        Num(recipe),

        Num(ability),

        recraft,

        Num(commission),

        Num(expiration),

        customerGUID,

        Num(sentAt),

        Now()

    )

    if not record then

        return false, reason

    end

    if type(H.NotifyCrafterCompletion) ~= "function" then

        return false, "Notification renderer unavailable"

    end

    return H.NotifyCrafterCompletion(record)

end

-- ================================================================
-- SIMULATED MATCHING TESTS
-- No native orders, materials or currency are used.
-- ================================================================

function H.TestCompletionMatching174()

    local now = 100000

    local guid = "Player-174-Test"

    local old = {

        characterGUID = guid,

        orderID = "1001",

        localID = 1,

        status = "Completed",

        created = now - 120,

        crafter = "TestCrafter-TestRealm",

        target = "testcrafter-testrealm",

        recipeID = 123456,

        abilityID = 654321,

        recraft = false,

        commission = 10000

    }

    local current = {}

    for k, v in pairs(old) do

        current[k] = v

    end

    current.orderID = "1002"

    current.localID = 2

    current.status = "Pending"

    current.created = now - 10

    local unbound = {}

    for k, v in pairs(current) do

        unbound[k] = v

    end

    unbound.orderID = nil

    unbound.localID = 3

    local function Match(

        rows,
        id,
        sent,
        sender,
        commission,
        customer

    )

        return FindCompletion174(

            rows,

            guid,

            sender or "TestCrafter-TestRealm",

            id,

            123456,

            654321,

            false,

            commission or 10000,

            now + 43200,

            customer or guid,

            sent or now,

            now

        )

    end

    local tests = {

        {
            "Valid order with 1 gold commission",

            Match({old, current}, "1002") == current
        },

        {
            "Old completed order rejected",

            Match({old, current}, "1001") == nil
        },

        {
            "Unknown order rejected",

            Match({current}, "9999") == nil
        },

        {
            "Unbound new order rejected",

            Match({unbound}, "1002") == nil
        },

        {
            "Duplicate native ID rejected",

            Match({current, current}, "1002") == nil
        },

        {
            "Stale completion rejected",

            Match({current}, "1002", now - 300) == nil
        },

        {
            "Wrong crafter rejected",

            Match(
                {current},
                "1002",
                now,
                "OtherCrafter-TestRealm"
            ) == nil
        },

        {
            "Wrong commission rejected",

            Match(
                {current},
                "1002",
                now,
                nil,
                20000
            ) == nil
        },

        {
            "Wrong customer rejected",

            Match(
                {current},
                "1002",
                now,
                nil,
                nil,
                "Player-Other"
            ) == nil
        },

        {
            "Completion older than order rejected",

            Match(
                {current},
                "1002",
                now - 30
            ) == nil
        }

    }

    return tests

end

local function Sync(orders, completeList)

    if type(orders) ~= "table" then
        return
    end

    local guid = Character()

    if not guid then
        return
    end

    local d = DB()

    local byID = {}
    local bound = {}

    AddResetOrderIDs(bound, guid)
    local candidates = {}
    local reverse = {}

    -- Index real Blizzard orders.

    for _, o in ipairs(orders) do

        local id = ID(o.orderID)

        if id then

            byID[id] = o

            observedIDs[id] = true

        end
    end

    -- Update previously matched orders.

    for _, r in ipairs(d.records) do

        if r.characterGUID == guid
            and r.orderID then

            bound[r.orderID] = true

            local o = byID[r.orderID]

            if o then

                Apply(r, o)

            elseif completeList
                and not IsTerminal(r.status) then

                -- An absent order is not necessarily completed.

                r.status = "Unverified"

            end
        end
    end

    -- Only match new orders when all result pages are available.

    if completeList then

        for _, r in ipairs(d.records) do

            if r.characterGUID == guid

                and not r.orderID

                and not r.ambiguous

                and not IsTerminal(r.status) then

                local list = {}

                for id, o in pairs(byID) do

                    if not bound[id]
                        and Matches(r, o) then

                        list[#list + 1] = id

                        reverse[id] =
                            (reverse[id] or 0) + 1

                    end
                end

                candidates[r] = list

            end
        end

        -- Require uniqueness in both directions.

        for r, list in pairs(candidates) do

            if #list == 1
                and reverse[list[1]] == 1 then

                r.orderID = list[1]

                r.baseline = nil

                if NativeStatus(
                    byID[r.orderID].orderState
                ) == "Completed" then

                    r.completion174Silent = true

                end

                Apply(
                    r,
                    byID[r.orderID]
                )

            elseif #list > 1

                or (
                    #list == 1
                    and reverse[list[1]] > 1
                ) then

                -- Never guess between ambiguous orders.

                r.ambiguous = true

                r.status = "Unverified"

            end
        end
    end

    lastSync = Now()

    if Refresh then
        Refresh()
    end
end

-- ================================================================
-- ORDER CANCELLATION
-- ================================================================

local function CancelCapture(id)

    cancelPending = {

        id = ID(id),

        guid = Character(),

        started = GetTime()

    }
end

local function CancelResponse(result)

    local req = cancelPending

    cancelPending = nil

    if not req
        or not req.id
        or not OK(result)
        or req.guid ~= Character()
        or GetTime() - req.started > 60 then

        return
    end

    for _, r in ipairs(DB().records) do

        if r.characterGUID == req.guid
            and r.orderID == req.id
            and not IsTerminal(r.status) then

            r.status = "Canceled"

            r.lastSeen = Now()

        end
    end

    if Refresh then
        Refresh()
    end
end

-- ================================================================
-- INSTALL BLIZZARD HOOKS
--
-- Observe native order placement and My Orders responses.
-- Never send extra automatic server requests.
-- ================================================================

local function Install()

    if not placementHook
        and C_CraftingOrders
        and type(C_CraftingOrders.PlaceNewOrder)
            == "function" then

        hooksecurefunc(

            C_CraftingOrders,

            "PlaceNewOrder",

            function(info)

                local ok, err = pcall(
                    Capture,
                    info
                )

                if not ok then
                    pending = nil
                end

            end
        )

        placementHook = true

    end

    -- Observe manual order cancellations.

    if not cancelHook

        and C_CraftingOrders

        and type(C_CraftingOrders.CancelOrder)
            == "function" then

        hooksecurefunc(

            C_CraftingOrders,

            "CancelOrder",

            CancelCapture

        )

        cancelHook = true

    end

    -- Locate the native My Orders page.

    local root =
        _G.ProfessionsCustomerOrdersFrame

    if not root
        or type(root.Pages) ~= "table" then

        return
    end

    for _, page in ipairs(root.Pages) do

        if not hookedPages[page]

            and type(page.UpdateOrderList)
                == "function"

            and ProfessionsCustomerOrdersMode

            and page.mode ==
                ProfessionsCustomerOrdersMode.Orders then

            hooksecurefunc(

                page,

                "UpdateOrderList",

                function(_, result, expectMoreRows)

                    if OK(result) then

                        local orders = Safe(
                            C_CraftingOrders.GetMyOrders
                        )

                        pcall(

                            Sync,

                            orders,

                            expectMoreRows == false

                        )
                    end

                end
            )

            hookedPages[page] = true

        end
    end
end

-- ================================================================
-- CHARACTER FILTER
-- ================================================================

local function Records()

    local out = {}

    local guid = Character()

    for _, r in ipairs(DB().records) do

        if allCharacters
            or r.characterGUID == guid then

            out[#out + 1] = r

        end
    end

    return out
end

-- ================================================================
-- CUSTOMER STATISTICS
-- ================================================================

local function Stats(rows)

    local s = {

        completed = 0,

        savings = 0,

        active = 0,

        commission = 0,

        unknown = 0,

        missingPrice = 0

    }

    for _, r in ipairs(rows) do

        local status =
            DisplayStatus(r)

        if status == "Completed" then

            s.completed =
                s.completed + 1

            s.commission =
                s.commission + r.commission

            if r.standard then

                s.savings =

                    s.savings +

                    math.max(
                        0,
                        r.standard - r.commission
                    )

            else

                s.missingPrice =
                    s.missingPrice + 1

            end

        elseif status == "Pending"
            or status == "In progress" then

            s.active = s.active + 1

        elseif not IsTerminal(status) then

            s.unknown = s.unknown + 1

        end
    end

    return s
end

-- ================================================================
-- NEWCRAFT UI HELPERS
-- ================================================================

local function Backdrop(f, r, g, b, er, eg, eb)

    f:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    f:SetBackdropColor(
        r, g, b, 0.98
    )

    f:SetBackdropBorderColor(
        er, eg, eb, 1
    )
end

local function Label(parent, font, x, y, text, width)

    local t = parent:CreateFontString(

        nil,

        "OVERLAY",

        font or "GameFontHighlightSmall"

    )

    t:SetPoint("TOPLEFT", x, y)

    t:SetJustifyH("LEFT")

    if width then

        t:SetWidth(width)

        t:SetWordWrap(false)

    end

    t:SetText(text or "")

    return t
end

local function Button(parent, x, y, w, h, text, click)

    local b = CreateFrame(

        "Button",

        nil,

        parent,

        "BackdropTemplate"

    )

    b:SetSize(w, h)

    b:SetPoint("TOPLEFT", x, y)

    Backdrop(
        b,
        0.16, 0.13, 0.055,
        0.945, 0.769, 0.059
    )

    b.text = b:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontNormalSmall"

    )

    b.text:SetPoint("CENTER")

    b.text:SetText(
        GOLD .. text .. END
    )

    b:SetScript(
        "OnClick",
        click
    )

    return b
end

-- ================================================================
-- STATUS COLORS
-- ================================================================

local function StatusColor(s)

    if s == "Completed" then
        return GREEN
    end

    if s == "Canceled"
        or s == "Rejected"
        or s == "Expired" then

        return RED
    end

    return ORANGE
end

-- ================================================================
-- CREATE ORDER HISTORY WINDOW
-- ================================================================

local function Build()

    if frame then
        return
    end

    frame = CreateFrame(

        "Frame",

        "NewCraftOrderHistoryPanel",

        UIParent,

        "BackdropTemplate"

    )

    frame:SetSize(550, 636)

    frame:SetPoint("CENTER")

    frame:SetFrameStrata("DIALOG")

    Backdrop(
        frame,
        0.035, 0.035, 0.05,
        0.945, 0.769, 0.059
    )

    frame:SetClampedToScreen(true)

    frame:SetMovable(true)

    frame:EnableMouse(true)

    frame:RegisterForDrag("LeftButton")

    frame:SetScript(
        "OnDragStart",
        frame.StartMoving
    )

    frame:SetScript(
        "OnDragStop",
        frame.StopMovingOrSizing
    )

    -- ============================================================
    -- HEADER
    -- ============================================================

    Label(

        frame,

        "GameFontNormalLarge",

        14,

        -12,

        GOLD ..
        "NewCraft Order History" ..
        END

    )

    Label(

        frame,

        nil,

        14,

        -35,

        GRAY ..
        "Your personal crafting statistics" ..
        END

    )

    Button(

        frame,

        508, -10, 30, 24,

        "X",

        function()
            frame:Hide()
        end

    )

    -- ============================================================
    -- CHARACTER FILTER
    -- ============================================================

    frame.filter = Button(

        frame,

        14, -59, 170, 24,

        "Current Character",

        function()

            allCharacters = not allCharacters

            pageIndex = 1

            Refresh()

        end

    )

    Button(

        frame,

        366, -59, 172, 24,

        "Refresh History",

        function()

            Install()

            Refresh()

            Print(
                "To verify status, open Crafting Orders > My Orders and refresh there."
            )

        end

    )

    -- ============================================================
    -- STATISTIC CARDS
    -- ============================================================

    frame.tiles = {}

    for i, title in ipairs({

        "COMPLETED CRAFTS",

        "TOTAL SAVINGS",

        "ACTIVE (LAST SEEN)",

        "COMPLETED COMMISSION"

    }) do

        local tile = CreateFrame(

            "Frame",

            nil,

            frame,

            "BackdropTemplate"

        )

        tile:SetSize(256, 55)

        tile:SetPoint(

            "TOPLEFT",

            14 + ((i - 1) % 2) * 268,

            -94 - math.floor((i - 1) / 2) * 63

        )

        Backdrop(

            tile,

            0.09, 0.09, 0.11,

            0.22, 0.22, 0.24

        )

        Label(
            tile,
            nil,
            9,
            -7,
            GRAY .. title .. END
        )

        frame.tiles[i] = Label(

            tile,

            "GameFontNormalLarge",

            9,

            -25,

            ""

        )
    end

    frame.note = Label(
        frame,
        nil,
        14,
        -220,
        "",
        522
    )

    Label(

        frame,

        "GameFontNormal",

        14,

        -245,

        GOLD ..
        "RECENT ORDERS" ..
        END

    )

    -- ============================================================
    -- ORDER ROWS
    -- ============================================================

    frame.rows = {}

    for i = 1, 5 do

        local row = CreateFrame(

            "Frame",

            nil,

            frame,

            "BackdropTemplate"

        )

        row:SetSize(522, 60)

        row:SetPoint(

            "TOPLEFT",

            14,

            -264 - (i - 1) * 63

        )

        Backdrop(

            row,

            0.09, 0.09, 0.11,

            0.18, 0.18, 0.20

        )

        -- Recipe icon.

        row.icon = row:CreateTexture(
            nil,
            "ARTWORK"
        )

        row.icon:SetSize(36, 36)

        row.icon:SetPoint(
            "LEFT",
            8,
            0
        )

        -- Item information.

        row.name = Label(
            row,
            "GameFontNormal",
            52, -6, "", 325
        )

        row.detail = Label(
            row,
            nil,
            52, -23, "", 325
        )

        row.date = Label(
            row,
            nil,
            52, -40, "", 325
        )

        -- Commission.

        row.money = Label(
            row,
            "GameFontNormal",
            382, -6, "", 130
        )

        row.money:SetJustifyH("RIGHT")

        -- Order status.

        row.status = Label(
            row,
            nil,
            382, -23, "", 130
        )

        row.status:SetJustifyH("RIGHT")

        -- Savings.

        row.save = Label(
            row,
            nil,
            382, -40, "", 130
        )

        row.save:SetJustifyH("RIGHT")

        -- ========================================================
        -- ORDER DETAILS TOOLTIP
        -- ========================================================

        row:EnableMouse(true)

        row:SetScript(

            "OnEnter",

            function(self)

                local r = self.record

                if not r then
                    return
                end

                GameTooltip:SetOwner(
                    self,
                    "ANCHOR_RIGHT"
                )

                GameTooltip:SetText(r.name)

                GameTooltip:AddLine(
                    "Customer: " .. r.character,
                    1, 1, 1, true
                )

                GameTooltip:AddLine(
                    "Crafter: " .. r.crafter,
                    1, 1, 1, true
                )

                GameTooltip:AddLine(
                    "Standard: " .. Money(r.standard),
                    1, 1, 1, true
                )

                GameTooltip:AddLine(
                    "Commission: " .. Money(r.commission),
                    1, 1, 1, true
                )

                GameTooltip:AddLine(

                    "Order ID: " ..

                    (r.orderID or "Not matched"),

                    1, 1, 1, true

                )

                if r.lastSeen then

                    GameTooltip:AddLine(

                        "Verified: " ..

                        date(
                            "%d.%m.%Y %H:%M",
                            r.lastSeen
                        ),

                        1, 1, 1, true

                    )
                end

                GameTooltip:Show()

            end

        )

        row:SetScript(

            "OnLeave",

            function()
                GameTooltip:Hide()
            end

        )

        frame.rows[i] = row

    end

    -- ============================================================
    -- EMPTY HISTORY
    -- ============================================================

    frame.empty = Label(

        frame,

        "GameFontNormal",

        24,

        -286,

        GRAY ..
        "No orders recorded yet." ..
        END

    )

    -- ============================================================
    -- PAGINATION
    -- ============================================================

    frame.prev = Button(

        frame,

        14, -588, 90, 25,

        "Previous",

        function()

            pageIndex =
                math.max(1, pageIndex - 1)

            Refresh()

        end

    )

    frame.next = Button(

        frame,

        448, -588, 90, 25,

        "Next",

        function()

            pageIndex = pageIndex + 1

            Refresh()

        end

    )

    frame.pages = Label(
        frame,
        nil,
        115, -596, "", 320
    )

    frame.pages:SetJustifyH("CENTER")

    -- ============================================================
    -- FOOTER
    -- ============================================================

    Label(

        frame,

        nil,

        14,

        -617,

        GRAY ..

        "NewCraft+ v" ..

        VERSION ..

        "  |  Status verified through My Orders" ..

        END

    )

    -- Allow closing with ESC.

    if UISpecialFrames then

        table.insert(

            UISpecialFrames,

            "NewCraftOrderHistoryPanel"

        )

    end

    frame:Hide()
end

-- ================================================================
-- REFRESH CUSTOMER DASHBOARD
-- ================================================================

Refresh = function()

    if not frame
        or not frame:IsShown() then

        return
    end

    local rows = Records()

    local s = Stats(rows)

    local maxPage = math.max(

        1,

        math.ceil(#rows / 5)

    )

    pageIndex =
        math.min(pageIndex, maxPage)

    -- Character filter label.

    frame.filter.text:SetText(

        GOLD ..

        (
            allCharacters
            and "All Characters"
            or "Current Character"
        ) ..

        END

    )

    -- Completed crafts.

    frame.tiles[1]:SetText(

        GOLD ..

        s.completed ..

        END

    )

    -- Total verified savings.

    frame.tiles[2]:SetText(

        GREEN ..

        Money(s.savings) ..

        END

    )

    -- Active orders.

    frame.tiles[3]:SetText(

        GOLD ..

        s.active ..

        END

    )

    -- Completed commission.

    frame.tiles[4]:SetText(

        Money(s.commission)

    )

    -- Display incomplete statistics explicitly.

    frame.note:SetText(

        ORANGE ..

        s.unknown ..

        " unverified / submitted" ..

        END ..

        GRAY ..

        "  |  " ..

        s.missingPrice ..

        " completed without price" ..

        END

    )

    frame.empty:SetShown(
        #rows == 0
    )

    -- ============================================================
    -- UPDATE ORDER ROWS
    -- ============================================================

    for i, row in ipairs(frame.rows) do

        local r =
            rows[(pageIndex - 1) * 5 + i]

        row.record = r

        row:SetShown(r ~= nil)

        if r then

            local status =
                DisplayStatus(r)

            row.icon:SetTexture(
                H.GetHistoryItemIcon(r)
            )

            row.name:SetText(

                "|cFFBB66FF" ..

                r.name ..

                END

            )

            row.detail:SetText(

                GRAY ..

                r.kind ..

                (
                    r.level
                    and (" / ilvl " .. r.level)
                    or ""
                ) ..

                " / " ..

                r.crafter ..

                END

            )

            row.date:SetText(

                GRAY ..

                date(
                    "%d.%m.%Y %H:%M",
                    r.created
                ) ..

                " / " ..

                r.character ..

                END

            )

            row.money:SetText(

                Money(r.commission)

            )

            row.status:SetText(

                StatusColor(status) ..

                status ..

                END

            )

            row.save:SetText(

                status == "Completed"

                and r.standard

                and (

                    GREEN ..

                    "Saved " ..

                    Money(

                        math.max(

                            0,

                            r.standard - r.commission

                        )

                    ) ..

                    END

                )

                or ""

            )

        end
    end

    -- ============================================================
    -- PAGE INFORMATION
    -- ============================================================

    frame.pages:SetText(

        #rows ..

        " orders  |  " ..

        pageIndex ..

        " / " ..

        maxPage

    )

    frame.prev:SetEnabled(
        pageIndex > 1
    )

    frame.next:SetEnabled(
        pageIndex < maxPage
    )
end

-- ================================================================
-- OPEN HISTORY
-- ================================================================

function H.Open()

    Install()

    Build()

    frame:Show()

    Refresh()

end

-- ================================================================
-- DIAGNOSTIC STATUS
-- ================================================================

function H.Status()

    Install()

    local count = 0

    for _ in pairs(hookedPages) do
        count = count + 1
    end

    local rows = Records()

    local s = Stats(rows)

    Print(

        "History v" ..

        VERSION ..

        " | Placement hook: " ..

        tostring(placementHook) ..

        " | My Orders hook: " ..

        count

    )

    Print(

        "Recorded: " ..

        #rows ..

        "; completed: " ..

        s.completed ..

        "; active (last seen): " ..

        s.active ..

        "; unverified: " ..

        s.unknown

    )

    Print(

        "Last My Orders sync: " ..

        (

            lastSync

            and date(
                "%d.%m.%Y %H:%M",
                lastSync
            )

            or "Not yet"

        )

    )

end

-- ================================================================
-- HISTORY COMMANDS
-- ================================================================

SLASH_NEWCRAFTORDERHISTORY1 =
    "/nchistory"

SlashCmdList.NEWCRAFTORDERHISTORY =
    function(msg)

        if (msg or "")
            :lower()
            :match("^%s*status%s*$") then

            H.Status()

        else

            H.Open()

        end

    end

-- ================================================================
-- MAIN NEWCRAFT COMMAND INTEGRATION
-- ================================================================

local prev =
    SlashCmdList.NEWCRAFTORDERPLUS

SlashCmdList.NEWCRAFTORDERPLUS =
    function(msg, ...)

        local cmd = (msg or "")
            :lower()
            :match("^%s*(.-)%s*$")

        if cmd == "history" then

            H.Open()

        elseif cmd == "catalogstatus"
            or cmd == "catalog" then

            local pve, pvp =
                NC.GetCatalogCounts()

            Print(
                "Version: " .. VERSION
            )

            Print(
                "PvE recipes: " .. pve
            )

            Print(
                "PvP recipes: " .. pvp
            )

            Print(
                "Total recipes: " .. (pve + pvp)
            )

            Print(
                "Crafter contacts: " ..
                #NC.GetCatalogContacts()
            )

        elseif prev then

            prev(msg, ...)

        end

    end

-- ================================================================
-- EVENTS
-- ================================================================

local events =
    CreateFrame("Frame")

for _, e in ipairs({

    "PLAYER_LOGIN",

    "ADDON_LOADED",

    "CRAFTINGORDERS_SHOW_CUSTOMER",

    "CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE",

    "CRAFTINGORDERS_ORDER_CANCEL_RESPONSE"

}) do

    events:RegisterEvent(e)

end

events:SetScript(

    "OnEvent",

    function(_, e, arg)

        -- ========================================================
        -- LOGIN
        -- ========================================================

        if e == "PLAYER_LOGIN" then

            DB()

            Install()



            C_Timer.After(

                0.1,

                function()



                    Install()

                end

            )

        -- ========================================================
        -- BLIZZARD CRAFTING ORDERS LOADED
        -- ========================================================

        elseif e == "ADDON_LOADED"

            and arg ==
                "Blizzard_ProfessionsCustomerOrders" then

            Install()

        -- ========================================================
        -- CUSTOMER CRAFTING ORDERS OPENED
        -- ========================================================

        elseif e == "CRAFTINGORDERS_SHOW_CUSTOMER" then

            Install()

            C_Timer.After(
                0,
                Install
            )

        -- ========================================================
        -- REAL ORDER PLACEMENT RESPONSE
        -- ========================================================

        elseif e ==
            "CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE" then

            Placement(arg)

        -- ========================================================
        -- REAL ORDER CANCELLATION RESPONSE
        -- ========================================================

        elseif e ==
            "CRAFTINGORDERS_ORDER_CANCEL_RESPONSE" then

            CancelResponse(arg)

        end

    end

)

-- ================================================================
-- UPDATE SMART SHOPPING VERSION FOOTER
--
-- Preserve the existing UIPolish design.
-- ================================================================

if NC.AuctionHouse

    and type(NC.AuctionHouse.Refresh) ==
        "function" then

    hooksecurefunc(

        NC.AuctionHouse,

        "Refresh",

        function()

            local p =
                _G.NewCraftShoppingPanel

            if p and p.Footer then

                p.Footer:SetText(

                    GRAY ..

                    "NewCraft+ v" ..

                    VERSION ..

                    END

                )

            end

        end

    )

end