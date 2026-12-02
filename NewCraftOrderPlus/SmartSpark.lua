local ADDON_NAME, NC = ...

-- NewCraft+ v0.8.3 - SmartSpark Hotfix 4

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local RESET = "|r"

local shoppingHooked, protectionHooked = false, false
local removed = 0
local activePanel, statusButton, insertButton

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

local function Read(fn, ...)
    if type(fn) ~= "function" then
        return false, nil, "API unavailable"
    end

    local ok, value = pcall(fn, ...)

    if not ok then
        return false, nil, tostring(value)
    end

    if issecretvalue and issecretvalue(value) then
        return false, nil, "Secret value"
    end

    return true, value
end

local function Safe(fn, ...)
    local ok, value = Read(fn, ...)

    if ok then
        return value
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

local function ReagentName(r)

    if type(r) ~= "table" then
        return nil
    end

    if r.itemID then

        return Safe(
            C_Item and C_Item.GetItemNameByID,
            r.itemID
        ) or (
            NC.Shopping
            and Safe(
                NC.Shopping.GetItemInfo,
                r.itemID
            )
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

local function IsSparkMaterial(m)

    if type(m) ~= "table" then
        return false
    end

    if IsSpark(m.name)
        or IsSpark(ReagentName(m)) then

        return true
    end

    local list =
        m.candidates or m.reagents

    if type(list) ~= "table"
        or #list == 0 then

        return false
    end

    for _, r in ipairs(list) do

        if not IsSpark(ReagentName(r)) then
            return false
        end
    end

    return true
end

-- ================================================================
-- REMOVE SPARK FROM SMART SHOPPING
-- ================================================================

local function FilterShopping(recipe)

    if type(recipe) ~= "table"
        or type(recipe.materials) ~= "table" then

        return recipe
    end

    local changed = false

    for i = #recipe.materials, 1, -1 do

        if IsSparkMaterial(recipe.materials[i]) then

            table.remove(recipe.materials, i)

            removed = removed + 1
            changed = true
        end
    end

    if changed then
        recipe.completed = false
    end

    return recipe
end

-- ================================================================
-- CURRENT CRAFTING ORDER
-- ================================================================

local function CurrentForm()

    local S = NC.Shopping

    local form =
        S and Safe(S.GetCurrentForm)

    if not form
        or not form.order
        or not form.transaction
        or form.committed
        or form.pendingOrderPlacement then

        return nil
    end

    local entry = Safe(
        NC.GetCatalogEntry,
        form.order.spellID
    )

    if not entry
        or Safe(NC.IsPvPRecipe, entry) then

        return nil
    end

    return form, entry
end

-- ================================================================
-- FIND REQUIRED SPARK
-- ================================================================

local function FindSpark(form)

    local S = NC.Shopping

    local plan =
        S and Safe(S.GetSlotPlan, form)

    if type(plan) ~= "table" then
        return nil
    end

    for _, slot in ipairs(plan) do

        if slot.special
            and not slot.retained
            and slot.complete == false
            and IsSparkMaterial(slot) then

            return slot
        end
    end
end

-- ================================================================
-- BLIZZARD REAGENT SCHEMATIC
-- ================================================================

local function GetSchematicSlot(form, spark)

    local tx = form.transaction

    local schematic = Safe(
        tx.GetRecipeSchematic,
        tx
    )

    local slots =
        schematic and schematic.reagentSlotSchematics

    return type(slots) == "table"
        and slots[spark.index]
        or nil
end

-- ================================================================
-- FIND NATIVE SPARK SLOT
-- ================================================================

local function GetNativeSlot(form, spark)

    local pool = form.reagentSlotPool

    if not pool
        or not pool.EnumerateActive then

        return nil
    end

    local expected =
        GetSchematicSlot(form, spark)

    if not expected then
        return nil
    end

    for slot in pool:EnumerateActive() do

        local index = Safe(
            slot.GetSlotIndex,
            slot
        )

        local schematic = Safe(
            slot.GetReagentSlotSchematic,
            slot
        )

        if index == spark.index
            or schematic == expected
            or (
                schematic
                and expected.slotIndex
                and schematic.slotIndex ==
                    expected.slotIndex
            ) then

            return slot
        end
    end
end

-- ================================================================
-- CHECK SLOT AVAILABILITY
-- ================================================================

local function CheckNativeSlot(slot)

    if not slot then
        return false, "Native Spark slot not found."
    end

    local ok, locked, err = Read(
        slot.IsUnallocatable,
        slot
    )

    if not ok then

        return false,
            "Slot lock check: " .. tostring(err)
    end

    if locked then
        return false, "Spark slot is locked."
    end

    if type(slot.SetReagent) ~= "function" then

        return false,
            "SetReagent API unavailable."
    end

    return true
end

-- ================================================================
-- AVAILABLE SPARKS
--
-- HOTFIX 4:
-- Inventory mode may legitimately return nil.
-- Pass the original value to the Blizzard API.
-- ================================================================

local function GetCandidates(form, spark)

    local tx = form.transaction

    local slot =
        GetSchematicSlot(form, spark)

    if not slot
        or not slot.required
        or slot.reagentType ~=
            Enum.CraftingReagentType.Modifying then

        return nil, "Invalid Spark schematic."
    end

    if not ProfessionsUtil
        or not ProfessionsUtil.GetReagentQuantityInPossession then

        return nil, "Inventory API unavailable."
    end

    -- Preserve the native inventory mode.
    -- Accept true, false and nil.

    local modeOK, mode, modeError = Read(
        tx.ShouldUseCharacterInventoryOnly,
        tx
    )

    if not modeOK then

        return nil,
            "Inventory mode API: " ..
            tostring(modeError)
    end

    if mode ~= nil
        and type(mode) ~= "boolean" then

        return nil,
            "Unexpected inventory mode: " ..
            type(mode)
    end

    local choices, seen = {}, {}

    for _, reagent in ipairs(slot.reagents or {}) do

        local name = ReagentName(reagent)

        local key =
            reagent.itemID
            and ("item:" .. reagent.itemID)

            or reagent.currencyID
            and ("currency:" .. reagent.currencyID)

        if key
            and not seen[key]
            and IsSpark(name) then

            seen[key] = true

            -- Required quantity.

            local required = Safe(
                slot.GetQuantityRequired,
                slot,
                reagent
            )

            if type(required) ~= "number" then

                if Safe(
                    slot.HasVariableQuantities,
                    slot
                ) == false then

                    required =
                        tonumber(slot.quantityRequired)
                end
            end

            -- Available quantity.
            -- nil is passed through unchanged.

            local ownedOK, owned, ownedError = Read(

                ProfessionsUtil.GetReagentQuantityInPossession,

                reagent,

                mode

            )

            -- Verify reagent dependencies.

            local depsOK, deps, depsError = Read(

                tx.AreDependentReagentsAllocated,

                tx,

                reagent

            )

            choices[#choices + 1] = {

                reagent = reagent,

                name = name,

                required = required,

                owned = owned,

                dependenciesOK = deps,

                error =
                    (not ownedOK and ownedError)
                    or (not depsOK and depsError),

                eligible =
                    type(required) == "number"
                    and required > 0
                    and ownedOK
                    and type(owned) == "number"
                    and owned >= required
                    and depsOK
                    and deps == true

            }
        end
    end

    return choices, nil, mode
end

-- ================================================================
-- INSERT SPARK
-- ================================================================

local function InsertSpark(saved, expectedForm)

    if InCombatLockdown
        and InCombatLockdown() then

        Print("Leave combat first.")
        return
    end

    local form = CurrentForm()

    if not form then

        Print("Open a supported PvE Crafting Order.")
        return
    end

    if expectedForm and form ~= expectedForm then
        return
    end

    local spark = FindSpark(form)

    if not spark then

        Print("No missing Spark detected.")
        return
    end

    local tx = form.transaction

    -- Do not overwrite an existing selection.

    if Safe(
        tx.HasAnyAllocations,
        tx,
        spark.index
    ) ~= false then

        Print(
            "Complete the current Spark selection manually."
        )

        return
    end

    -- Check native Spark slot.

    local native =
        GetNativeSlot(form, spark)

    local allowed, reason =
        CheckNativeSlot(native)

    if not allowed then

        Print(RED .. reason .. RESET)
        return
    end

    if type(tx.OverwriteAllocation) ~= "function"
        or type(form.UpdateListOrderButton) ~= "function" then

        Print("Blizzard allocation API unavailable.")
        return
    end

    -- Find a suitable Spark.

    local choices, err =
        GetCandidates(form, spark)

    if not choices then

        Print(err)
        return
    end

    local selected, count = nil, 0

    local schematic = GetSchematicSlot(form, spark)

    for _, c in ipairs(choices) do

        if c.eligible then

            local matches = not saved

            if saved and c.reagent.itemID then

                local n = 0

                for _, v in ipairs(saved) do

                    if v.itemID == c.reagent.itemID
                        and v.quantity == c.required
                        and (
                            v.dataSlotIndex == nil
                            or (
                                schematic
                                and v.dataSlotIndex
                                    == schematic.dataSlotIndex
                            )
                        ) then

                        n = n + 1

                    end

                end

                matches = n == 1

            end

            if matches then

                selected = c
                count = count + 1

            end

        end

    end

    if count ~= 1 then

        Print(

            count == 0

            and "No verified suitable Spark available. Use /ncspark."

            or "Multiple Sparks available. Select one manually."

        )

        return
    end

    -- Apply the Spark using the native Blizzard transaction.
    -- Never submit the crafting order automatically.

    local ok, failure = pcall(function()

        tx:OverwriteAllocation(

            spark.index,

            selected.reagent,

            selected.required

        )

        native:SetReagent(
            selected.reagent
        )

        if native.SetHighlightShown
            and native.IsOriginalReagentSet then

            native:SetHighlightShown(
                not native:IsOriginalReagentSet()
            )
        end

        form:UpdateListOrderButton()

    end)

    if not ok then

        Print(

            RED ..

            "Spark selection error: " ..

            tostring(failure) ..

            RESET

        )

        return
    end

    -- Verify the actual allocation.

    if Safe(
        tx.HasAllAllocations,
        tx,
        spark.index
    ) ~= true then

        Print(
            "Spark allocation not verified. Check manually."
        )

        return
    end

    Print(

        GREEN ..

        "Spark inserted: " ..

        RESET ..

        selected.name ..

        " x" ..

        selected.required

    )

    -- Prepare a new personal order after inserting Spark.
    -- Saved drafts are handled by Order Recovery.

    if not saved
        and type(NC.PrepareAfterSpark) == "function" then

        NC.PrepareAfterSpark(form)

    end

    local AP = NC.AdvancedProtection

    if AP then
        Safe(AP.Refresh)
    end
end

function NC.RestoreSavedSpark(form, saved)

    if type(saved) ~= "table"
        or #saved == 0 then

        return

    end

    if CurrentForm() ~= form
        or not FindSpark(form) then

        return

    end

    InsertSpark(saved, form)

end

-- ================================================================
-- SMART SPARK BUTTONS
-- ================================================================

local function MakeButton(panel, visibleText)

    local b = CreateFrame(

        "Button",

        nil,

        panel,

        "BackdropTemplate"

    )

    if visibleText then

        b:SetBackdrop({

            bgFile =
                "Interface\\Buttons\\WHITE8X8",

            edgeFile =
                "Interface\\Buttons\\WHITE8X8",

            edgeSize = 1

        })

        b:SetBackdropColor(
            0.15, 0.12, 0.035, 1
        )

        b:SetBackdropBorderColor(
            241/255, 196/255, 15/255, 1
        )

        b.Text = b:CreateFontString(

            nil,

            "OVERLAY",

            "GameFontNormal"

        )

        b.Text:SetPoint("CENTER")

        b.Text:SetText(
            GOLD ..
            "Insert Spark" ..
            RESET
        )
    end

    b:SetScript(
        "OnClick",
        function()
            InsertSpark()
        end
    )

    b:SetScript("OnEnter", function(self)

        GameTooltip:SetOwner(
            self,
            "ANCHOR_RIGHT"
        )

        GameTooltip:SetText(
            "Smart Spark Selection"
        )

        GameTooltip:AddLine(
            "Click to insert a suitable Spark.",
            1, 1, 1, true
        )

        GameTooltip:Show()
    end)

    b:SetScript("OnLeave", function()

        GameTooltip:Hide()

    end)

    b:Hide()

    return b
end

-- ================================================================
-- BUTTON VISIBILITY
-- ================================================================

local function HideButtons()

    if statusButton then
        statusButton:Hide()
    end

    if insertButton then
        insertButton:Hide()
    end
end

local function Attach(button, target)

    local level =
        target:GetFrameLevel() + 5

    -- No layout updates when the button
    -- is already attached correctly.

    if button.NCRC3Target == target
        and button:IsShown()
        and button:GetFrameLevel() == level then

        return

    end

    button:ClearAllPoints()

    button:SetAllPoints(target)

    button:SetFrameLevel(level)

    button.NCRC3Target = target

    button:Show()

end

-- ================================================================
-- FIND SELECT YOUR SPARK STATUS BOX
-- ================================================================

local function FindReadyBox(panel)

    for _, child in ipairs({
        panel:GetChildren()
    }) do

        if child.Title
            and child.Title.GetText
            and child.Description
            and child:IsShown() then

            local title =
                child.Title:GetText()

            if type(title) == "string"
                and title:find(
                    "SELECT YOUR SPARK",
                    1,
                    true
                ) then

                return child
            end
        end
    end
end

-- ================================================================
-- UPDATE BUTTON POSITIONS
--
-- Never overwrite the status text here.
-- ================================================================

function NC.CanMergeSpark()

    local form = CurrentForm()

    return form ~= nil
        and FindSpark(form) ~= nil

end

local function UpdateButtons()

    -- NC_RC3_SPARK_IDLE_GUARD

    local panel = _G.NewCraftOrderPlusPanel

    if not panel
        or not panel:IsVisible() then

        HideButtons()

        return

    end

    -- Check whether Spark selection is required
    -- before reading the crafting reagent plan.

    local ready = FindReadyBox(panel)

    if not ready then

        HideButtons()

        return

    end

    local form = CurrentForm()

    if not form
        or not FindSpark(form) then

        HideButtons()

        return

    end

    if activePanel ~= panel then

        HideButtons()

        activePanel = panel

        statusButton =
            MakeButton(panel, false)

    end

    Attach(statusButton, ready)

end
-- ================================================================
-- INSTALL INTEGRATIONS
-- ================================================================

local function Install()

    local S, AP =
        NC.Shopping,
        NC.AdvancedProtection

    -- Remove Spark from Smart Shopping.

    if not shoppingHooked
        and S
        and type(S.GetTrackedRecipe) == "function" then

        local original =
            S.GetTrackedRecipe

        S.GetTrackedRecipe = function(...)

            return FilterShopping(
                original(...)
            )

        end

        shoppingHooked = true

        S.GetTrackedRecipe()
    end

    -- Stable status text.
    -- Advanced Protection owns the description.

    if not protectionHooked
        and AP
        and type(AP.Evaluate) == "function" then

        local original =
            AP.Evaluate

        AP.Evaluate = function(...)

            local result =
                original(...)

            if type(result) == "table"
                and result.title == "SELECT YOUR SPARK" then

                result.description =
                    "Click to insert your Spark."

            end

            return result
        end

        protectionHooked = true

        if type(AP.Refresh) == "function" then

            hooksecurefunc(

                AP,

                "Refresh",

                UpdateButtons

            )
        end
    end
end

-- ================================================================
-- DIAGNOSTIC COMMAND
-- ================================================================

SLASH_NEWCRAFTSMARTSPARK1 =
    "/ncspark"

SlashCmdList.NEWCRAFTSMARTSPARK =
    function(message)

        Install()

        Print(
            "SmartSpark hotfix 4: LOADED"
        )

        Print(

            "Shopping filter: " ..

            tostring(shoppingHooked) ..

            "; removed: " ..

            removed

        )

        Print(

            "Stable text hook: " ..

            tostring(protectionHooked)

        )

        -- Manual insertion command.

        if (message or "")
            :lower()
            :match("^%s*insert%s*$") then

            InsertSpark()
            return
        end

        local form =
            CurrentForm()

        local spark =
            form and FindSpark(form)

        if not spark then

            Print(
                "No missing Spark in an open supported PvE order."
            )

            return
        end

        Print(

            "Spark slot: " ..

            tostring(spark.index) ..

            "; required: " ..

            tostring(spark.required)

        )

        local allowed, reason =
            CheckNativeSlot(
                GetNativeSlot(form, spark)
            )

        Print(

            allowed

            and "Slot available: YES"

            or tostring(reason)

        )

        -- Read candidate data.

        local choices, err, mode =
            GetCandidates(form, spark)

        if not choices then

            Print(err)
            return
        end

        Print(

            "Inventory mode: " ..

            tostring(mode) ..

            " (accepted)"

        )

        if #choices == 0 then

            Print("No named Spark candidates found.")

        end

        for _, c in ipairs(choices) do

            Print(

                c.name ..

                " | Owned: " ..

                tostring(c.owned) ..

                " | Required: " ..

                tostring(c.required) ..

                " | Dependencies: " ..

                tostring(c.dependenciesOK) ..

                " | Eligible: " ..

                tostring(c.eligible)

            )

            if c.error then

                Print(

                    "Candidate API: " ..

                    tostring(c.error)

                )

            end
        end
    end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")

events:SetScript("OnEvent", function(self)

    self:UnregisterEvent(
        "PLAYER_LOGIN"
    )

    Install()

    -- NEWCRAFT CLEAN STARTUP

    C_Timer.NewTicker(
        0.3,
        UpdateButtons
    )
end)