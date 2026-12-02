local ADDON_NAME, NC = ...
local S, AH = NC.Shopping, NC.AuctionHouse

if not S or not AH then return end

-- ================================================================
-- NEWCRAFT+
-- PHASE 2A - SMART RECIPE QUEUE
-- ================================================================

local MAX_RECIPES = 20
local GOLD = "|cFFF1C40F"
local R = "|r"
local QUESTION_ICON = 134400

local function Print(text)
    print(GOLD .. "[NewCraft+] " .. R .. text)
end

local function Safe(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end

    local ok, a, b, c = pcall(fn, ...)

    if ok then
        return a, b, c
    end
end

-- ================================================================
-- SAVED VARIABLES
-- ================================================================

local function Store()
    local key = UnitGUID("player")

    if not key then return end

    local db = NewCraftOrderPlusDB

    if type(db) ~= "table" then
        db = {}
        NewCraftOrderPlusDB = db
    end

    if type(db.shopping) ~= "table" then
        db.shopping = {}
    end

    if type(db.recipeQueue2) ~= "table" then
        db.recipeQueue2 = {}
    end

    local q = db.recipeQueue2[key]

    if type(q) ~= "table" then
        q = {
            items = {},
            serial = 0
        }

        db.recipeQueue2[key] = q
    end

    if type(q.items) ~= "table" then
        q.items = {}
    end

    q.serial = tonumber(q.serial) or 0

    return db.shopping, key, q
end

-- ================================================================
-- RECIPE DISPLAY
-- ================================================================

local function RecipeIcon(recipe)

    if not recipe then
        return QUESTION_ICON
    end

    local function Valid(value)
        local id = tonumber(value)

        if id and id > 0
            and id ~= QUESTION_ICON then

            return id
        end
    end

    local icon =
        Valid(recipe.icon)
        or Valid(recipe.itemIcon)
        or Valid(recipe.outputIcon)

    if icon then
        return icon
    end

    local itemID = tonumber(recipe.outputItemID)

    if itemID then
        icon = Valid(Safe(
            C_Item and C_Item.GetItemIconByID,
            itemID
        ))
    end

    local T = C_TradeSkillUI

    if not icon and recipe.recipeID and T then

        local schematic = Safe(
            T.GetRecipeSchematic,
            recipe.recipeID,
            recipe.isRecraft == true
        )

        if type(schematic) == "table" then

            itemID =
                tonumber(schematic.outputItemID)
                or itemID

            icon = Valid(Safe(
                C_Item and C_Item.GetItemIconByID,
                itemID
            )) or Valid(schematic.icon)

        end

        if not icon then

            local output = Safe(
                T.GetRecipeOutputItemData,
                recipe.recipeID
            )

            if type(output) == "table" then

                itemID =
                    tonumber(output.itemID)
                    or itemID

                icon = Valid(Safe(
                    C_Item and C_Item.GetItemIconByID,
                    itemID
                )) or Valid(output.icon)

            end
        end

        if not icon then

            local info = Safe(
                T.GetRecipeInfo,
                recipe.recipeID
            )

            if type(info) == "table" then
                icon = Valid(info.icon)
            end

        end
    end

    if icon then

        recipe.icon = icon
        recipe.outputItemID = itemID

        return icon

    end

    return QUESTION_ICON
end

local function RecipeLabel(recipe, size)
    size = tonumber(size) or 14

    return string.format(
        "|T%d:%d:%d:0:0|t %s",
        RecipeIcon(recipe),
        size,
        size,
        tostring(recipe and recipe.name or "Recipe")
    )
end

-- ================================================================
-- RECIPE IDENTITY
-- ================================================================

local function NumberRecipe(q, recipe)
    if not recipe then return end

    if type(recipe.queue2ID) ~= "number" then
        q.serial = q.serial + 1
        recipe.queue2ID = q.serial
    else
        q.serial = math.max(q.serial, recipe.queue2ID)
    end
end

local function Recipes(q, active)
    local list = {}

    NumberRecipe(q, active)

    if active then
        list[#list + 1] = active
    end

    for _, recipe in ipairs(q.items) do
        NumberRecipe(q, recipe)
        list[#list + 1] = recipe
    end

    table.sort(list, function(a, b)
        return (a.queue2ID or 0) < (b.queue2ID or 0)
    end)

    return list
end

function S.GetRecipeQueue()
    local _, _, q = Store()

    return q and Recipes(q, S.GetTrackedRecipe()) or {}
end

local function Take(q, recipe)
    for i, r in ipairs(q.items) do
        if r == recipe then
            table.remove(q.items, i)
            return true
        end
    end
end

-- ================================================================
-- BLIZZARD TRACKING
-- ================================================================

local function Native(recipe, tracked)
    if recipe
        and C_TradeSkillUI
        and C_TradeSkillUI.SetRecipeTracked then

        pcall(
            C_TradeSkillUI.SetRecipeTracked,
            recipe.recipeID,
            tracked,
            recipe.isRecraft == true
        )
    end
end

local function SameNative(a, b)
    return a and b
        and a.recipeID == b.recipeID
        and (a.isRecraft == true) == (b.isRecraft == true)
end

local function Busy()
    local a = _G.AuctionHouseFrame

    return (
        a
        and a:IsVisible()
        and a.BuyDialog
        and a.BuyDialog:IsShown()
    ) or (
        S.IsQueuePurchaseBusy
        and S.IsQueuePurchaseBusy()
    )
end

-- ================================================================
-- FIND SAVED RECIPE
-- ================================================================

function S.GetQueuedForForm(form)
    local _, _, q = Store()

    local active = S.GetTrackedRecipe()

    if S.MatchesForm(active, form) then
        return active
    end

    if q then
        for _, recipe in ipairs(q.items) do
            if S.MatchesForm(recipe, form) then
                return recipe
            end
        end
    end
end

-- ================================================================
-- SELECT RECIPE
-- ================================================================

local function Select(recipe)
    if Busy() then
        Print("Finish the current purchase first.")
        return
    end

    local shopping, key, q = Store()

    if not q or not recipe then return end

    local active = S.GetTrackedRecipe()

    if recipe == active then return end

    if not Take(q, recipe) then return end

    NumberRecipe(q, active)

    if active then
        q.items[#q.items + 1] = active
    end

    shopping[key] = recipe

    if not SameNative(active, recipe) then
        Native(active, false)
    end

    Native(recipe, true)

    AH.Refresh()

    local attempts = 0

    local function SearchSelectedRecipe()

        local auction = _G.AuctionHouseFrame

        if not auction
            or not auction:IsVisible()
            or S.GetTrackedRecipe() ~= recipe
            or Busy() then

            return
        end

        local missing = false

        for _, material in ipairs(recipe.materials or {}) do

            if (S.GetMissingToBuy(material) or 0) > 0
                and S.CanSearch(material) then

                missing = true
                break
            end
        end

        if not missing then
            return
        end

        attempts = attempts + 1

        if not AH.SearchAll(true)
            and attempts < 5 then

            C_Timer.After(
                0.4,
                SearchSelectedRecipe
            )
        end
    end

    SearchSelectedRecipe()
end

-- ================================================================
-- TRACK AND REFRESH
-- ================================================================

local originalTrack = S.TrackCurrentRecipe

S.TrackCurrentRecipe = function(...)
    if Busy() then
        Print("Finish the current purchase first.")
        return
    end

    local shopping, key, q = Store()
    local form = S.GetCurrentForm()

    if not q or not form then
        return originalTrack(...)
    end

    local active = S.GetTrackedRecipe()
    local target = S.GetQueuedForForm(form)
    local list = Recipes(q, active)

    if not target and #list >= MAX_RECIPES then
        Print("Recipe queue is full (20 recipes).")
        return
    end

    if target and target ~= active then
        shopping[key] = target
    end

    local ok, err = pcall(originalTrack, ...)
    local after = S.GetTrackedRecipe()

    if not ok
        or not S.MatchesForm(after, form)
        or after == target then

        shopping[key] = active

        if not ok then
            Print("Tracking failed: " .. tostring(err))
        end

        return
    end

    if target then
        Take(q, target)
        after.queue2ID = target.queue2ID

        if target.nc83 then
            after.nc83 = target.nc83
        end
    end

    if active and active ~= target then
        q.items[#q.items + 1] = active

        if not SameNative(active, after) then
            Native(active, false)
        end
    end

    NumberRecipe(q, after)

    AH.Refresh()
end

-- ================================================================
-- REMOVE ONLY THE SELECTED RECIPE
-- ================================================================

local originalClear = S.Clear

function S.RemoveQueuedRecipe(recipe, quiet)
    local shopping, key, q = Store()

    if not q or not recipe then
        return false
    end

    local active = S.GetTrackedRecipe()

    if active == recipe then
        originalClear(true)

        local list = Recipes(q, nil)
        local nextRecipe = list[1]

        if nextRecipe then
            Take(q, nextRecipe)
            shopping[key] = nextRecipe
            Native(nextRecipe, true)
        end
    elseif not Take(q, recipe) then
        return false
    end

    if quiet ~= true then
        Print("Recipe removed from queue.")
    end

    AH.Refresh()
    return true
end

S.Clear = function(quiet)
    if Busy() then
        Print("Finish the current purchase first.")
        return
    end

    local recipe = S.GetTrackedRecipe()

    if recipe then
        S.RemoveQueuedRecipe(recipe, quiet)
    end
end

-- ================================================================
-- QUEUE NAVIGATION
-- ================================================================

local function Move(step)
    local _, _, q = Store()
    local active = S.GetTrackedRecipe()

    if not q or not active then return end

    local list = Recipes(q, active)

    if #list < 2 then return end

    for i, r in ipairs(list) do
        if r == active then
            Select(list[((i - 1 + step) % #list) + 1])
            return
        end
    end
end

-- ================================================================
-- COMBINED MATERIAL REQUIREMENTS
-- ================================================================

local function Shared(list)
    local result = {}
    local byID = {}

    for _, r in ipairs(list) do
        for _, m in ipairs(r.materials or {}) do
            if not m.manual
                and m.itemID
                and S.CanSearch(m) then

                local entry = byID[m.itemID]

                if not entry then
                    entry = {
                        itemID = m.itemID,
                        quality = m.quality,
                        required = 0
                    }

                    byID[m.itemID] = entry
                    result[#result + 1] = entry
                end

                entry.required = entry.required + (tonumber(m.required) or 0)
            end
        end
    end

    return result
end

function S.GetCombinedQueueMaterials()
    return Shared(S.GetRecipeQueue())
end

-- ================================================================
-- UI HELPERS
-- ================================================================

local function Button(parent, label, step, x)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")

    b:SetSize(26, 22)
    b:SetPoint("LEFT", parent, "LEFT", x, 0)

    b:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1
    })

    b:SetBackdropColor(0.08, 0.08, 0.09, 1)
    b:SetBackdropBorderColor(0.94, 0.77, 0.06, 1)

    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)

    b:SetScript("OnDisable", function(self)
        self:SetAlpha(0.45)
    end)

    b:SetScript("OnEnable", function(self)
        self:SetAlpha(1)
    end)

    b:SetScript("OnClick", function()
        Move(step)
    end)

    return b
end

local function Remember(object)
    if not object then
        return
    end

    local point, rel, rp, x, y = object:GetPoint(1)

    object.NCQueue2Base = {
        point = point,
        rel = rel,
        rp = rp,
        x = x or 0,
        y = y or 0
    }
end

local function ApplyShift(object, delta)
    if not object then return end

    Remember(object)

    local b = object.NCQueue2Base

    if not b or not b.point then return end

    object:ClearAllPoints()
    object:SetPoint(
        b.point,
        b.rel,
        b.rp,
        b.x,
        b.y - delta
    )
end

local function EnsureQueueBar(p)
    if p.NCQueue2 then
        return p.NCQueue2
    end

    local n = CreateFrame("Frame", nil, p)

    n:SetSize(352, 28)
    n:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -96)

    n.prev = Button(n, "<", -1, 0)
    n.next = Button(n, ">", 1, 326)

    n.label = n:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    n.label:SetPoint("CENTER", 0, 0)
    n.label:SetTextColor(0.94, 0.77, 0.06)

    n.name = n:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    n.name:SetPoint("TOP", n.label, "BOTTOM", 0, -2)
    n.name:SetTextColor(1, 1, 1)
    n.name:SetJustifyH("CENTER")
    n.name:SetWidth(290)

    p.NCQueue2 = n
    return n
end

local function AdjustPanel(p, delta)
    p.NCQueue2BaseHeight = p:GetHeight()

    for _, row in ipairs({ p:GetChildren() }) do
        if row.Material and row.Search then
            ApplyShift(row, delta)
        end
    end

    for _, object in ipairs({
        p.Previous,
        p.Next,
        p.PageText,
        p.Summary,
        p.EstimateNote,
        p.CompleteText,
        p.SearchAll,
        p.Clear
    }) do
        ApplyShift(object, delta)
    end

    p:SetHeight((p.NCQueue2BaseHeight or p:GetHeight()) + delta)
end

-- ================================================================
-- SMART SHOPPING INTEGRATION
-- ================================================================

local oldRefresh = AH.Refresh

AH.Refresh = function(...)
    oldRefresh(...)

    local p = _G.NewCraftShoppingPanel

    if not p then return end

    local _, _, q = Store()
    local active = S.GetTrackedRecipe()

    if not q or not active or not p:IsVisible() then
        if p.NCQueue2 then
            p.NCQueue2:Hide()
        end

        AdjustPanel(p, 0)
        return
    end

    local list = Recipes(q, active)

    if not p.NCQueueRecipeIcon then

        p.NCQueueRecipeIcon =
            p:CreateTexture(nil, "ARTWORK")

        p.NCQueueRecipeIcon:SetTexCoord(
            0.08, 0.92, 0.08, 0.92
        )

    end

    if not p.NCQueueRecipeBackground then

        local background = p:CreateTexture(
            nil,
            "ARTWORK",
            nil,
            -1
        )

        background:SetColorTexture(
            0.10, 0.10, 0.12, 1
        )

        background:SetPoint(
            "TOPLEFT",
            p,
            "TOPLEFT",
            14,
            -51
        )

        background:SetPoint(
            "TOPRIGHT",
            p,
            "TOPRIGHT",
            -14,
            -51
        )

        background:SetHeight(38)

        p.NCQueueRecipeBackground =
            background

    end

    p.NCQueueRecipeBackground:Show()

    local recipeIcon = p.NCQueueRecipeIcon

    recipeIcon:SetSize(26, 26)
    recipeIcon:ClearAllPoints()
    recipeIcon:SetPoint(
        "TOPLEFT", p, "TOPLEFT", 22, -57
    )

    local desiredIcon

    if S.IsCombinedShopping
        and S.IsCombinedShopping() then

        desiredIcon =
            "Interface\\AddOns\\NewCraftOrderPlus\\Media\\NCShopping"

    else

        desiredIcon = RecipeIcon(active)

    end

    if recipeIcon.NCStableIcon ~= desiredIcon
        or not recipeIcon:GetTexture() then

        recipeIcon:SetTexture(desiredIcon)

        recipeIcon.NCStableIcon = desiredIcon

    end
    recipeIcon:Show()

    local name = p.RecipeName
    local font, _, flags = name:GetFont()

    if font then
        name:SetFont(font, 16, flags or "")
    end

    name:ClearAllPoints()

    name:SetPoint(
        "LEFT", recipeIcon, "RIGHT", 7, 0
    )

    name:SetWidth(p:GetWidth() - 70)
    name:SetHeight(26)
    name:SetJustifyH("LEFT")
    name:SetJustifyV("MIDDLE")
    name:SetWordWrap(false)

    name:SetText(
        "|cFFA335EE"
        .. tostring(active.name or "Recipe")
        .. "|r"
    )

    if p.NCVisual96HeaderLine then

        local line = p.NCVisual96HeaderLine

        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -45)
        line:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -45)

    end

    p.Clear.Text:SetText("Remove Selected Recipe")

    if #list < 2 then
        if p.NCQueue2 then
            p.NCQueue2:Hide()
        end

        AdjustPanel(p, 32)
        return
    end

    local n = EnsureQueueBar(p)

    for i, r in ipairs(list) do
        if r == active then
            n.label:SetText(
                GOLD .. "RECIPE QUEUE  " .. i .. "/" .. #list .. R
            )

            n.name:Hide()
            break
        end
    end

    n.prev:SetEnabled(not Busy())
    n.next:SetEnabled(not Busy())
    n:Show()

    AdjustPanel(p, 68)
end

-- ================================================================
-- QUEUE COMMANDS
-- ================================================================

local previous = SlashCmdList.NEWCRAFTSHOPPING

SlashCmdList.NEWCRAFTSHOPPING = function(message, ...)
    local cmd = (message or ""):lower():match("^%s*(.-)%s*$")
    local index = cmd:match("^queue select (%d+)$")

    if cmd == "queue"
        or cmd == "queue materials"
        or index then

        local _, _, q = Store()

        if not q then return end

        local active = S.GetTrackedRecipe()
        local list = Recipes(q, active)

        if index then
            Select(list[tonumber(index)])

        elseif cmd == "queue materials" then
            Print("Combined auction materials:")

            for _, m in ipairs(S.GetCombinedQueueMaterials()) do
                local missing = S.GetMissingToBuy(m)
                local name = S.GetMaterialDisplay(m)

                Print(
                    tostring(name)
                    .. ": "
                    .. tostring(m.required)
                    .. " required; "
                    .. tostring(missing or "?")
                    .. " to buy"
                )
            end

        else
            Print("Recipe queue: " .. #list .. "/" .. MAX_RECIPES)

            for i, r in ipairs(list) do
                Print(
                    i
                    .. ". "
                    .. RecipeLabel(r, 18)
                    .. (
                        r == active
                        and " [Selected]"
                        or ""
                    )
                )
            end

            Print("/ncshop queue select <number> | /ncshop queue materials")
        end

    elseif previous then
        previous(message, ...)
    end
end