local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- BACKGROUND INTEGRATION v0.8.2
-- ================================================================

local VERSION = NC.Config.Version



local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local ORANGE = "|cFFFFB74D"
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
-- REGISTER OFFICIAL CRAFTERS
-- ================================================================

local function RegisterContacts()

    local A = NC.Availability

    if not A
        or type(A.GetSettings) ~= "function" then

        return
    end

    local settings = A.GetSettings()

    if type(settings) ~= "table" then
        return
    end

    if type(settings.contacts) ~= "table" then
        settings.contacts = {}
    end

    local function Key(name)

        return type(name) == "string"

            and name
                :gsub("'", "")
                :gsub("%s+", "")
                :lower()

            or nil
    end

    local seen = {}

    -- Preserve existing contacts.

    for _, name in ipairs(settings.contacts) do

        local key = Key(name)

        if key then
            seen[key] = true
        end
    end

    -- Import official PvE and PvP crafters.

    for _, name in ipairs(
        NC.GetCatalogContacts()
    ) do

        local key = Key(name)

        if key and not seen[key] then

            settings.contacts[
                #settings.contacts + 1
            ] = name

            seen[key] = true
        end
    end
end

-- ================================================================
-- SMART ORDER PROTECTION
--
-- Preserve original checks.
-- Customize readiness messages for special reagents.
-- ================================================================

local AP = NC.AdvancedProtection

if AP and type(AP.Evaluate) == "function" then

    local Evaluate = AP.Evaluate

    AP.Evaluate = function(...)

        local result = Evaluate(...)

        local form = NC.GetCatalogForm()

        if not result
            or not form
            or form.pendingOrderPlacement then

            return result
        end

        local entry = NC.GetCatalogEntry(
            form.order.spellID
        )

        if not entry then
            return result
        end

        local special =
            NC.GetMissingSpecialReagents(form)

        local commission =
            NC.GetDiscountedPrice(

                entry,

                form.order.isRecraft == true
            )

        -- UNKNOWN PVE PRICE

        if type(commission) ~= "number" then

            result.ready = false
            result.prepared = false
            result.commission = false

            result.state = "PREPARED"

            result.title =

                special.spark

                and "SELECT YOUR SPARK"

                or "PRICE NOT CONFIRMED"

            result.description =
                "Waiting for item level verification."

        -- MISSING PVP HERALDRY

        elseif special.heraldry
            and not result.ready then

            result.title =
                "HERALDRY REQUIRED"

            result.description =
                "Select the required Competitor's Heraldry."

        end

        return result
    end
end

-- ================================================================
-- CATALOG STATUS
-- ================================================================

local function CatalogStatus()

    local pve, pvp =
        NC.GetCatalogCounts()

    Print(

        "Version: " ..

        VERSION
    )

    Print(

        "PvE recipes: " ..

        pve
    )

    Print(

        "PvP recipes: " ..

        pvp
    )

    Print(

        "Total recipes: " ..

        (pve + pvp)
    )

    Print(

        "Crafter contacts: " ..

        #NC.GetCatalogContacts()
    )
end

-- ================================================================
-- PRICE DIAGNOSTICS
-- ================================================================

local function PriceDiagnostics()

    local form =
        NC.GetCatalogForm()

    local entry =

        form

        and NC.GetCatalogEntry(
            form.order.spellID
        )

    if not entry then

        Print(
            "Open a supported crafting order first."
        )

        return
    end

    local price = NC.GetRecipePriceState(
        form,
        entry
    )

    local special =
        NC.GetMissingSpecialReagents(form)

    Print(

        "Item: " ..

        entry.name
    )

    Print(

        "Recipe ID: " ..

        tostring(form.order.spellID)
    )

    Print(

        "Crafter: " ..

        entry.crafter
    )

    -- VERIFIED PRICE

    if price.verified then

        Print(

            price.pvp

            and "Type: PvP - fixed price"

            or price.level

            and (
                "Target item level: " ..
                price.level
            )

            or "Fixed price"
        )

        Print(

            "Standard price: " ..

            price.standard ..

            " G"
        )

        Print(

            GREEN ..

            "NewCraft+ price: " ..

            (price.commission / 10000) ..

            " G" ..

            RESET
        )

    -- ESTIMATED PRICE

    else

        Print(

            ORANGE ..

            "Price not confirmed." ..

            RESET
        )

        if price.previewCommission then

            Print(

                "NewCraft+ price from: " ..

                (price.previewCommission / 10000) ..

                " G (estimate)"
            )
        end

        Print(

            tostring(

                price.reason

                or "Price unavailable"
            )
        )
    end

    -- SPECIAL REAGENTS

    if special.spark then

        Print(

            ORANGE ..

            "Spark required." ..

            RESET
        )
    end

    if special.heraldry then

        Print(

            ORANGE ..

            "Competitor's Heraldry required." ..

            RESET
        )
    end

    Print(

        "Minimum quality rule: " ..

        tostring(
            NC.GetMinimumQualityRule(entry)
        )
    )

    if price.link then
        Print(price.link)
    end
end

-- ================================================================
-- SLASH COMMANDS
-- ================================================================

local previous =
    SlashCmdList.NEWCRAFTORDERPLUS

SlashCmdList.NEWCRAFTORDERPLUS =
    function(message, ...)

        local cmd = (message or "")

            :match("^%s*(.-)%s*$")

            :lower()

        if cmd == "catalogstatus"
            or cmd == "catalog" then

            CatalogStatus()

        elseif cmd == "price" then

            PriceDiagnostics()

        elseif previous then

            previous(
                message,
                ...
            )
        end
    end

-- ================================================================
-- PLAYER LOGIN
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent(
    "PLAYER_LOGIN"
)

events:SetScript("OnEvent", function(self)

    self:UnregisterEvent(
        "PLAYER_LOGIN"
    )

    -- Keep the correct version after all modules load.



    RegisterContacts()

    local pve, pvp =
        NC.GetCatalogCounts()

    -- NEWCRAFT CLEAN STARTUP

    -- NEWCRAFT CLEAN STARTUP

    -- NEWCRAFT CLEAN STARTUP
end)