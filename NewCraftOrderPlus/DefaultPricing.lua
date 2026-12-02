local _, NC = ...

local S = NC.Shopping
local U = NC.UniversalRecipes

if not S
    or not U
    or not NC.GetCatalogEntry then

    return

end

-- ================================================================
-- NEWCRAFT+
-- GLOBAL DEFAULT PRICING
-- ================================================================

local TIERS = {

    [305] = 1000,

    [318] = 2000,

    [331] = 3000

}

local HERALDRY = 1000

local lookup = NC.GetCatalogEntry

local resolving = false

local preference = {}
local choices = {}

-- ================================================================
-- GLOBAL PRICE POLICY
-- ================================================================

local function SetPrices(e, pvp)

    if pvp then

        e.pvp = true

        e.prices = nil

        e.craftPrice = HERALDRY

        e.recraftPrice = HERALDRY

    else

        e.pvp = nil

        e.prices = TIERS

        e.craftPrice = nil

        e.recraftPrice = nil

    end

    return e

end

NC.Config.Discount = 50

-- Apply unified pricing to the existing catalog.

for _, e in pairs(NC.Catalog or {}) do

    SetPrices(e, e.pvp == true)

end

-- ================================================================
-- SAFE API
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
-- HERALDRY DETECTION
-- ================================================================

local function HasHeraldry(name)

    return type(name) == "string"

        and name:lower():find(
            "heraldry",
            1,
            true
        ) ~= nil

end

local function ReagentName(r)

    if r.itemID then

        return Safe(
            S.GetItemInfo,
            r.itemID
        )

    elseif r.currencyID then

        local info = Safe(

            C_CurrencyInfo
                and C_CurrencyInfo.GetCurrencyInfo,

            r.currencyID

        )

        return info and info.name

    end

end

-- ================================================================
-- CLASSIFY RECIPE
-- ================================================================

local function Classify(form, id)

    local schema

    if form.order.isRecraft then

        schema = Safe(

            C_TradeSkillUI
                and C_TradeSkillUI.GetRecipeSchematic,

            id,

            false

        )

    else

        schema = Safe(

            form.transaction
                and form.transaction.GetRecipeSchematic,

            form.transaction

        )

    end

    if type(schema) ~= "table"

        or type(
            schema.reagentSlotSchematics
        ) ~= "table" then

        return nil

    end

    local uncertain = false

    for _, slot in ipairs(
        schema.reagentSlotSchematics
    ) do

        if slot.required then

            local yes = false
            local no = false
            local unknown = false

            local label =

                slot.slotInfo

                and slot.slotInfo.slotText

            if HasHeraldry(label) then

                return true

            end

            for _, r in ipairs(
                slot.reagents or {}
            ) do

                local name = ReagentName(r)

                if not name then

                    unknown = true

                elseif HasHeraldry(name) then

                    yes = true

                else

                    no = true

                end

            end

            if yes
                and not no
                and not unknown then

                return true

            end

            if yes or unknown then

                uncertain = true

            end

        end

    end

    if uncertain then

        return nil

    end

    return false

end

-- ================================================================
-- PERSISTENT RECIPE PRICE CACHE
-- ================================================================

local function Cache()

    local db = NewCraftOrderPlusDB

    if type(db) ~= "table" then

        return nil

    end

    if type(db.defaultPricing1) ~= "table" then

        db.defaultPricing1 = {}

    end

    return db.defaultPricing1

end

-- ================================================================
-- BUILD PRICED RECIPE
-- ================================================================

local function MakeEntry(e, id, pvp)

    return SetPrices({

        recipeID = id,

        itemID = tonumber(e.itemID),

        name = e.name,

        profession = e.profession,

        crafter = e.crafter,

        minQuality = pvp
            and "none"
            or "max",

        NCDefaultPrice = true

    }, pvp)

end

-- ================================================================
-- UNIVERSAL RECIPE PRICING
-- ================================================================

local function Resolve(form, id)

    local e = U.GetEntry(form)

    -- Only confirmed learned recipes are eligible.

    if not e

        or e.learned ~= true

        or type(e.crafter) ~= "string"

        or e.crafter == "" then

        return nil

    end

    local itemID = tonumber(e.itemID)

    if not itemID or itemID <= 0 then

        return nil

    end

    -- Preserve alternative learned crafters.

    choices[id] = e.NCChoices
        or {e.crafter}

    for _, name in ipairs(choices[id]) do

        if name == preference[id] then

            e.crafter = name

            break

        end

    end

    local pvp = Classify(form, id)

    if pvp == nil then

        return nil

    end

    local cache = Cache()

    if cache then

        cache[id] = {

            itemID = e.itemID,

            name = e.name,

            profession = e.profession,

            crafter = e.crafter,

            pvp = pvp

        }

    end

    return MakeEntry(e, id, pvp)

end

-- ================================================================
-- GLOBAL CATALOG LOOKUP
-- ================================================================

function NC.GetCatalogEntry(id, ...)

    local entry, isTest = lookup(id, ...)

    if entry or resolving then

        return entry, isTest

    end

    id = tonumber(id)

    if not id then

        return nil

    end

    local form =

        NC.GetCatalogForm
            and NC.GetCatalogForm()

        or S.GetCurrentForm()

    if form

        and form.order

        and tonumber(form.order.spellID)
            == id then

        resolving = true

        local result = Safe(
            Resolve,
            form,
            id
        )

        resolving = false

        return result, false

    end

    -- Allow Smart Shopping to read prices
    -- outside the Crafting Orders window.

    local cache = Cache()

    local e = cache and cache[id]

    if type(e) == "table"

        and type(e.pvp) == "boolean" then

        return MakeEntry(
            e,
            id,
            e.pvp
        ), false

    end

end

-- ================================================================
-- AUTOMATIC PANEL REFRESH
-- ================================================================

local refresh = U.Refresh

if type(refresh) == "function" then

    U.Refresh = function(...)

        refresh(...)

        local p = _G.NewCraftOrderPlusPanel

        if InCombatLockdown()

            or (p and p:IsShown()) then

            return

        end

        local f = S.GetCurrentForm()

        if not f

            or f.pendingOrderPlacement then

            return

        end

        local e = NC.GetCatalogEntry(
            f.order.spellID
        )

        if e

            and e.NCDefaultPrice

            and NC.RefreshCatalogPanel then

            NC.RefreshCatalogPanel()

        end

    end

end

-- ================================================================
-- ALTERNATIVE CRAFTER SELECTION
-- No additional UI button.
-- ================================================================

SLASH_NEWCRAFTDEFAULTPRICE1 = "/ncprice"

SlashCmdList.NEWCRAFTDEFAULTPRICE = function(msg)

    local f = S.GetCurrentForm()

    if InCombatLockdown()

        or not f

        or f.pendingOrderPlacement then

        return

    end

    local id = tonumber(f.order.spellID)

    local e = NC.GetCatalogEntry(id)

    if not e or not e.NCDefaultPrice then

        return

    end

    local list = choices[id] or {}

    if msg == "next" and #list > 1 then

        for i, name in ipairs(list) do

            if name == e.crafter then

                preference[id] =
                    list[i % #list + 1]

                break

            end

        end

        if NC.RefreshCatalogPanel then

            NC.RefreshCatalogPanel()

        end

    end

end