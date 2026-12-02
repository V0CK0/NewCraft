local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- UI POLISH v0.8.4 - HOTFIX 1
-- ================================================================

local VERSION = NC.Config.Version

-- NC102_DISPLAY_VERSION_FIX
if NC
    and type(NC.PatchNotesData) == "table"
    and type(NC.PatchNotesData[1]) == "table"
    and NC.PatchNotesData[1].version == "1.0.2" then

    VERSION = "1.0.2"

end

local S = NC.Shopping
local AH = NC.AuctionHouse
local AP = NC.AdvancedProtection



local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local GRAY = "|cFF999999"
local RED = "|cFFFF6666"
local RESET = "|r"

local CHECK =
    "|TInterface\\RaidFrame\\ReadyCheck-Ready:13:13|t "

-- ================================================================
-- BUTTON COLORS
-- ================================================================

local styles = {

    gold = {
        bg = {0.16, 0.13, 0.055},
        border = {0.945, 0.769, 0.059},
        text = {1, 0.84, 0.18}
    },

    green = {
        bg = {0.09, 0.20, 0.14},
        border = {0.33, 0.87, 0.53},
        text = {0.40, 1, 0.65}
    },

    gray = {
        bg = {0.13, 0.13, 0.15},
        border = {0.35, 0.35, 0.38},
        text = {0.75, 0.75, 0.75}
    }

}

-- ================================================================
-- HELPERS
-- ================================================================

local function Print(message)

    print(
        GOLD ..
        "[NewCraft+] " ..
        RESET ..
        tostring(message)
    )

end

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, value = pcall(fn, ...)

    if not ok
        or (issecretvalue and issecretvalue(value)) then

        return nil

    end

    return value

end

-- ================================================================
-- BUTTON DESIGN
-- ================================================================

local function Paint(button, state, label)

    if not button or not button.Text then
        return
    end

    local style = styles[state]

    button:SetAlpha(1)

    button:SetBackdropColor(
        style.bg[1],
        style.bg[2],
        style.bg[3],
        1
    )

    button:SetBackdropBorderColor(
        style.border[1],
        style.border[2],
        style.border[3],
        1
    )

    button.Text:SetTextColor(
        style.text[1],
        style.text[2],
        style.text[3],
        1
    )

    button.Text:SetShadowColor(
        0, 0, 0, 0
    )

    if label then
        button.Text:SetText(label)
    end

end

-- ================================================================
-- SHOPPING MATERIALS
-- ================================================================

local function AllShoppingCollected(recipe)

    if not recipe
        or type(recipe.materials) ~= "table"
        or #recipe.materials == 0 then

        return false

    end

    for _, material in ipairs(recipe.materials) do

        if Safe(
            S.GetMissing,
            material
        ) ~= 0 then

            return false

        end

    end

    return true

end

-- ================================================================
-- SMART SHOPPING DESIGN
-- ================================================================

local function PolishShopping()

    local panel =
        _G.NewCraftShoppingPanel

    if not panel or not panel:IsVisible() then
        return
    end

    local recipe =
        S.GetTrackedRecipe()

    if not recipe then
        return
    end

    -- Material buttons.

    for _, row in ipairs({
        panel:GetChildren()
    }) do

        if row:IsShown()
            and row.Material
            and row.Search
            and row.Name
            and row.Quantity
            and row.Price then

            local button = row.Search

            local missing = Safe(
                S.GetMissing,
                row.Material
            )

            if missing == 0 then

                Paint(
                    button,
                    "green",
                    CHECK .. "DONE"
                )

            elseif button:IsEnabled() then

                Paint(
                    button,
                    "gold",
                    "SEARCH"
                )

            else

                Paint(
                    button,
                    "gray"
                )

            end

        end

    end

    -- Shopping completion.

    local all =
        AllShoppingCollected(recipe)

    if panel.SearchAll then

        if all then

            Paint(
                panel.SearchAll,
                "green",
                CHECK ..
                "All Shopping Materials Collected"
            )

        elseif panel.SearchAll:IsEnabled() then

            Paint(
                panel.SearchAll,
                "gold",
                "Search Missing Materials"
            )

        else

            Paint(
                panel.SearchAll,
                "gray"
            )

        end

    end

    -- Order summary.

    if all
        and panel.Summary
        and panel.Summary.Materials then

        panel.Summary.Materials:SetText(
            GREEN ..
            "No purchase required" ..
            RESET
        )

    end

    -- Version footer.

    if panel.Footer then

        panel.Footer:SetText(
            GRAY ..
            "NewCraft+ v" ..
            VERSION ..
            RESET
        )

    end

end

-- ================================================================
-- AUCTION HOUSE REFRESH
-- ================================================================

if S
    and AH
    and type(AH.Refresh) == "function" then

    local original =
        AH.Refresh

    AH.Refresh = function(...)

        original(...)

        PolishShopping()

    end

end

-- ================================================================
-- PRESERVE PURCHASE SUMMARY
-- ================================================================

if S
    and type(S.TrackCurrentRecipe) == "function" then

    local original =
        S.TrackCurrentRecipe

    S.TrackCurrentRecipe = function(...)

        local before =
            S.GetTrackedRecipe()

        local form =
            S.GetCurrentForm()

        local same =
            before
            and form
            and S.MatchesForm(before, form)

        local meta =
            same and before.nc83

        original(...)

        local after =
            S.GetTrackedRecipe()

        if type(meta) == "table"
            and after
            and after ~= before
            and S.MatchesForm(after, form) then

            after.nc83 = meta

            local auction =
                _G.AuctionHouseFrame

            if AH
                and auction
                and auction:IsVisible() then

                AH.Refresh()

            end

        end

    end

end

-- ================================================================
-- SPARK DETECTION
-- ================================================================

local function IsSpark(name)

    if type(name) ~= "string" then
        return false
    end

    name = name
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :match("^%s*(.-)%s*$")
        :lower()

    return name == "spark"
        or name:match("^spark%s") ~= nil

end

-- ================================================================
-- CURRENT CRAFTING ORDER
-- ================================================================

local function CurrentForm()

    local form =
        S and Safe(S.GetCurrentForm)

    if not form
        or not form.order
        or not form.transaction
        or form.committed then

        return nil

    end

    if not Safe(
        NC.GetCatalogEntry,
        form.order.spellID
    ) then

        return nil

    end

    return form

end

-- ================================================================
-- LIVE MATERIAL CHECK
--
-- Always inspect the actual crafting transaction.
-- Never use the filtered Smart Shopping list.
-- ================================================================

local function ReadLiveMaterials(form)

    local plan = Safe(
        S.GetSlotPlan,
        form
    )

    if type(plan) ~= "table"
        or #plan == 0 then

        return false, nil

    end

    local all = true
    local spark = nil

    for _, slot in ipairs(plan) do

        if not slot.retained then

            -- Read the current allocation directly.

            local complete = Safe(
                form.transaction.HasAllAllocations,
                form.transaction,
                slot.index
            )

            if complete == nil then
                complete = slot.complete
            end

            local allocated = Safe(
                form.transaction.AccumulateAllocations,
                form.transaction,
                slot.index
            )

            if type(allocated) ~= "number" then
                allocated = slot.allocated
            end

            local required =
                tonumber(slot.required)

            -- Explicitly verify the Spark quantity.
            -- Do not rely only on the cached completion flag.

            if slot.special
                and IsSpark(slot.name)
                and not slot.variable
                and required
                and required > 0
                and type(allocated) == "number"
                and allocated < required then

                complete = false

            end

            -- All materials must pass the live check.

            if complete ~= true
                or slot.lowQuality
                or slot.qualityUnknown then

                all = false

            end

            -- Record the currently missing Spark.

            if slot.special
                and IsSpark(slot.name)
                and complete == false then

                local detail =
                    "Not provided"

                if required
                    and required > 0
                    and type(allocated) == "number" then

                    detail =
                        tostring(allocated) ..
                        "/" ..
                        tostring(required)

                end

                spark = {

                    name = slot.name,

                    detail = detail,

                    color = RED

                }

            end

        end

    end

    -- Verify dependent crafting reagents.

    if Safe(
        form.transaction.HasMissingDependentReagents,
        form.transaction
    ) ~= false then

        all = false

    end

    return all, spark

end

-- ================================================================
-- CURRENT PROTECTION SNAPSHOT
-- ================================================================

local lastResult
local lastForm
local lastAll

-- ================================================================
-- ADVANCED PROTECTION - SPARK HOTFIX
--
-- Restore SELECT YOUR SPARK whenever the actual
-- required Spark is missing.
-- ================================================================

local function FixProtection(result, form, spark)

    if not spark
        or form.pendingOrderPlacement then

        return result

    end

    -- If the previous evaluation is not available,
    -- use a conservative state that cannot mark
    -- the order as ready.

    if type(result) ~= "table" then

        result = {

            issues = {},

            missing = 0,

            lowQuality = 0,

            unknown = true,

            crafter = false,

            commission = false,

            quality = false,

            nativeReady = false

        }

    end

    -- Do not modify a result cached by another module.

    local copy = {}

    for key, value in pairs(result) do
        copy[key] = value
    end

    result = copy

    -- Preserve all other material issues.
    -- Replace the Spark issue with its current quantity.

    local issues = {}
    local found = false

    for _, issue in ipairs(result.issues or {}) do

        if IsSpark(issue.name) then

            if not found then
                issues[#issues + 1] = spark
            end

            found = true

        else

            issues[#issues + 1] = issue

        end

    end

    if not found then
        issues[#issues + 1] = spark
    end

    result.issues = issues

    local missing =
        tonumber(result.missing) or 0

    result.missing = math.max(
        1,
        missing + (found and 0 or 1)
    )

    -- A missing Spark must prevent the ready state.

    result.ready = false
    result.prepared = false
    result.commission = false

    result.state = "PREPARED"

    result.title =
        "SELECT YOUR SPARK"

    result.description =
        "Click to insert your Spark."

    return result

end

-- ================================================================
-- INTEGRATE LIVE CHECK WITH ADVANCED PROTECTION
--
-- One evaluation supplies both the material details
-- and the customer tracking button state.
-- ================================================================

if AP
    and type(AP.Evaluate) == "function" then

    local original =
        AP.Evaluate

    AP.Evaluate = function(...)

        local result =
            original(...)

        local form =
            CurrentForm()

        lastForm = form
        lastAll = false
        lastResult = nil

        if form then

            local all, spark =
                ReadLiveMaterials(form)

            result = FixProtection(
                result,
                form,
                spark
            )

            lastAll = all

        end

        lastResult = result

        return result

    end

end

-- ================================================================
-- CUSTOMER PANEL - ALL MATERIALS COLLECTED
--
-- Do not hook SetEnabled.
-- The original tracking button remains controlled
-- exclusively by Shopping.lua.
-- ================================================================

local activeTrack
local completeFrame

local function HideComplete()

    if completeFrame then
        completeFrame:Hide()
    end

end

-- ================================================================
-- CREATE COMPLETION OVERLAY
-- ================================================================

local function InstallTrack(track)

    if activeTrack == track
        and completeFrame then

        return

    end

    HideComplete()

    activeTrack = track

    local frame = CreateFrame(

        "Button",

        nil,

        track,

        "BackdropTemplate"

    )

    frame:SetAllPoints(track)

    frame:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    local style =
        styles.green

    frame:SetBackdropColor(
        style.bg[1],
        style.bg[2],
        style.bg[3],
        1
    )

    frame:SetBackdropBorderColor(
        style.border[1],
        style.border[2],
        style.border[3],
        1
    )

    local label =
        frame:CreateFontString(

            nil,

            "OVERLAY",

            "GameFontNormal"

        )

    label:SetPoint("CENTER")

    label:SetTextColor(
        style.text[1],
        style.text[2],
        style.text[3],
        1
    )

    label:SetShadowColor(
        0, 0, 0, 0
    )

    label:SetText(

        CHECK ..

        "All Materials Collected"

    )

    -- Prevent clicking the underlying tracking action
    -- while the completion overlay is visible.

    frame:EnableMouse(true)

    if frame.SetPropagateMouseClicks then

        frame:SetPropagateMouseClicks(false)

    end

    frame:SetScript(
        "OnClick",
        function() end
    )

    frame:Hide()

    completeFrame = frame

    -- Hide the completion overlay when the original
    -- tracking button or crafting panel closes.

    track:HookScript("OnHide", function(self)

        if activeTrack == self then
            HideComplete()
        end

    end)

end

-- ================================================================
-- UPDATE CUSTOMER PANEL
-- ================================================================

local function PolishCrafting()

    local panel =
        _G.NewCraftOrderPlusPanel

    local track =
        _G.NewCraftShoppingTrackButton

    local form =
        CurrentForm()

    local result =
        lastResult

    -- Never show a green completion state when
    -- any required material is missing or unknown.

    if not panel
        or not panel:IsVisible()
        or not track
        or not track:IsVisible()
        or not form
        or form.pendingOrderPlacement
        or form ~= lastForm
        or not lastAll
        or type(result) ~= "table"
        or result.missing ~= 0
        or result.lowQuality ~= 0
        or result.unknown ~= false then

        HideComplete()

        return

    end

    -- Every required material has passed.

    InstallTrack(track)

    completeFrame:SetFrameLevel(

        track:GetFrameLevel() + 5

    )

    completeFrame:Show()

end

-- ================================================================
-- ADVANCED PROTECTION REFRESH
--
-- Reuse the result of the current evaluation.
-- No repeated Evaluate calls from UIPolish.
-- ================================================================

if AP
    and type(AP.Refresh) == "function" then

    local original =
        AP.Refresh

    AP.Refresh = function(...)

        lastResult = nil
        lastForm = nil
        lastAll = false

        original(...)

        PolishCrafting()

    end

end

-- ================================================================
-- CATALOG STATUS
-- ================================================================

local previous =
    SlashCmdList.NEWCRAFTORDERPLUS

SlashCmdList.NEWCRAFTORDERPLUS =
    function(message, ...)

        local command = (message or "")

            :lower()

            :match("^%s*(.-)%s*$")

        if command == "catalogstatus"
            or command == "catalog" then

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

        elseif previous then

            previous(message, ...)

        end

    end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local events =
    CreateFrame("Frame")

events:RegisterEvent(
    "PLAYER_LOGIN"
)

events:SetScript("OnEvent", function(self)

    self:UnregisterEvent(
        "PLAYER_LOGIN"
    )



    C_Timer.After(0, function()



        -- NEWCRAFT CLEAN STARTUP

    end)

end)