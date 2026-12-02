local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- UNIVERSAL RECIPE SUPPORT v0.9.7
-- ================================================================

local U = {}

NC.UniversalRecipes = U

local S = NC.Shopping
local V = NC.VisualIdentity
local T = C_TradeSkillUI or {}

local VERSION = NC.Config.Version

local GOLD = "|cFFF1C40F"
local GRAY = "|cFF999999"
local GREEN = "|cFF55DD88"
local RED = "|cFFFF6666"
local ORANGE = "|cFFFFB74D"
local PURPLE = "|cFFA335EE"
local R = "|r"

local MEDIA =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\"

local panel
local exportFrame
local lastError

-- ================================================================
-- HELPERS
-- ================================================================

local function Print(s)

    print(
        GOLD ..
        "[NewCraft+] " ..
        R ..
        tostring(s)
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

local function Key(s)

    if type(s) ~= "string" then
        return ""
    end

    return s
        :gsub("[ '%s]", "")
        :gsub("’", "")
        :lower()

end

-- ================================================================
-- SAVED VARIABLES
--
-- Use a separate database branch.
-- Existing history, shopping and settings remain untouched.
-- ================================================================

local function DB()

    local db = NewCraftOrderPlusDB

    if type(db) ~= "table" then
        return nil
    end

    if type(db.universal97) ~= "table" then
        db.universal97 = {}
    end

    if type(db.universal97.scans) ~= "table" then
        db.universal97.scans = {}
    end

    return db.universal97.scans

end

-- ================================================================
-- PROFESSION DETECTION
-- ================================================================

local baseIDs = {

    [164] = "Blacksmithing",

    [165] = "Leatherworking",

    [171] = "Alchemy",

    [197] = "Tailoring",

    [202] = "Engineering",

    [333] = "Enchanting",

    [755] = "Jewelcrafting",

    [773] = "Inscription"

}

local function Profession(info)

    if type(info) ~= "table" then
        return nil
    end

    return baseIDs[info.parentProfessionID]
        or baseIDs[info.professionID]

end

local function ProfessionOf(id, ability)

    local p = Profession(
        Safe(
            T.GetProfessionInfoByRecipeID,
            id
        )
    )

    if p then
        return p
    end

    local name = Safe(
        T.GetProfessionNameForSkillLineAbility,
        ability
    )

    for _, value in pairs(baseIDs) do

        if Key(name) == Key(value) then
            return value
        end

    end

    return nil, name

end

-- ================================================================
-- CRAFTER PROFESSION ASSIGNMENTS
--
-- Read existing catalog assignments.
-- Do not maintain a separate duplicate contact list.
-- ================================================================

local function Crafters(profession)

    local counts = {}

    for _, entry in pairs(NC.Catalog or {}) do

        if entry.profession == profession

            and type(entry.crafter) == "string" then

            counts[entry.crafter] =
                (counts[entry.crafter] or 0) + 1

        end

    end

    return counts

end

-- ================================================================
-- LEARNED RECIPE DATABASE
--
-- Local scans take precedence over distributed scan data.
-- ================================================================

local function Learned(crafter, profession, id)

    local localData = DB() or {}

    local localChar = localData[crafter]

    local shared =
        NC.UniversalRecipeKnowledge or {}

    local sharedChar =
        shared[crafter]

    local snapshot =
        localChar and localChar[profession]

    if not snapshot then

        snapshot =
            sharedChar and sharedChar[profession]

    end

    return type(snapshot) == "table"
        and snapshot[id] == true

end

-- ================================================================
-- SPECIALIZATION DETECTION
--
-- Blacksmithing:
-- Weapons / Plate Armor
--
-- Leatherworking:
-- Leather Armor / Mail Armor
-- ================================================================

local function Preferred(profession, itemID)

    if not itemID

        or not C_Item

        or not C_Item.GetItemInfoInstant then

        return nil

    end

    local ok, _, _, _, _, _, classID, subClassID =
        pcall(
            C_Item.GetItemInfoInstant,
            itemID
        )

    if not ok then
        return nil
    end

    local category

    if profession == "Blacksmithing" then

        if classID == 2 then

            category = "Weapons"

        elseif classID == 4
            and subClassID == 4 then

            category = "Plate Armor"

        end

    elseif profession == "Leatherworking"
        and classID == 4 then

        if subClassID == 2 then

            category = "Leather Armor"

        elseif subClassID == 3 then

            category = "Mail Armor"

        end

    end

    if not category then
        return nil
    end

    local counts = {}

    for _, e in pairs(NC.Catalog or {}) do

        if e.profession == profession

            and e.category == category

            and e.crafter then

            counts[e.crafter] =
                (counts[e.crafter] or 0) + 1

        end

    end

    local best, count

    for name, n in pairs(counts) do

        if not best

            or n > count

            or (n == count and name < best) then

            best = name
            count = n

        end

    end

    return best

end

-- ================================================================
-- SMART CRAFTER ASSIGNMENT
--
-- Priority:
-- 1. Learned recipe
-- 2. Matching specialization
-- 3. Existing catalog coverage
-- 4. Deterministic name sorting
-- ================================================================

function U.SelectCrafter(profession, id, itemID)

    if not profession then
        return nil, false
    end

    local counts = Crafters(profession)

    local preferred =
        Preferred(profession, itemID)

    local choices = {}

    for name, n in pairs(counts) do

        choices[#choices + 1] = {

            name = name,

            count = n,

            learned =
                Learned(name, profession, id),

            preferred =
                name == preferred

        }

    end

    table.sort(choices, function(a, b)

        if a.learned ~= b.learned then
            return a.learned
        end

        if a.preferred ~= b.preferred then
            return a.preferred
        end

        if a.count ~= b.count then
            return a.count > b.count
        end

        return a.name < b.name

    end)

    if choices[1] then

        return choices[1].name,
            choices[1].learned

    end

    return nil, false

end

-- ================================================================
-- UNIVERSAL RECIPE DETECTION
--
-- Verified catalog recipes always take priority.
-- ================================================================

function U.GetEntry(form)

    if not form

        or not form.order

        or not form.transaction then

        return nil

    end

    local id =
        tonumber(form.order.spellID)

    if not id

        or id <= 0

        or NC.GetCatalogEntry(id) then

        return nil

    end

    local schematic = Safe(

        form.transaction.GetRecipeSchematic,

        form.transaction

    )

    local info = Safe(

        T.GetRecipeInfo,

        id

    )

    local prof, localized = ProfessionOf(

        id,

        form.order.skillLineAbilityID

    )

    local itemID =
        tonumber(form.order.itemID)

        or (
            schematic
            and tonumber(schematic.outputItemID)
        )

    local name =
        (schematic and schematic.name)

        or (info and info.name)

        or ("Recipe " .. id)

    local crafter, learned =
        U.SelectCrafter(prof, id, itemID)

    return {

        recipeID = id,

        name = name,

        profession =
            prof or localized or "Crafting",

        crafter = crafter,

        learned = learned,

        itemID = itemID,

        icon =

            (
                itemID

                and Safe(
                    C_Item and C_Item.GetItemIconByID,
                    itemID
                )
            )

            or (info and info.icon)

            or 134400,

        universal = true

        -- IMPORTANT:
        -- No prices.
        -- No craftPrice.
        -- No recraftPrice.
        -- No automatic discounts.

    }

end

-- ================================================================
-- UNIVERSAL ACTION COMPATIBILITY
--
-- Reuse existing Shopping and Smart Spark implementations.
-- Provide an unpriced entry only during a synchronous action.
-- Always restore the original catalog lookup.
-- ================================================================

local function WithEntry(form, entry, callback, ...)

    if type(callback) ~= "function"

        or S.GetCurrentForm() ~= form

        or form.pendingOrderPlacement

        or form.committed

        or InCombatLockdown() then

        return false

    end

    local original = NC.GetCatalogEntry

    NC.GetCatalogEntry = function(id, ...)

        local real, isTest =
            original(id, ...)

        if real then

            return real, isTest

        end

        if tonumber(id) == entry.recipeID

            and S.GetCurrentForm() == form then

            return entry, false

        end

        return nil

    end

    local ok, err = pcall(callback, ...)

    -- Restore even when the action fails.

    NC.GetCatalogEntry = original

    if not ok then

        Print(
            RED ..
            tostring(err) ..
            R
        )

    end

    return ok

end

-- ================================================================
-- SMART SPARK DETECTION
-- ================================================================

local function IsSpark(name)

    if type(name) ~= "string" then
        return false
    end

    name = name
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :lower()

    return name == "spark"

        or name:match("^spark%s") ~= nil

end

local function SparkSlot(slot)

    if not slot.special

        or slot.retained

        or slot.complete ~= false then

        return false

    end

    if IsSpark(slot.name) then
        return true
    end

    if type(slot.candidates) ~= "table"

        or #slot.candidates == 0 then

        return false

    end

    for _, c in ipairs(slot.candidates) do

        local name

        if c.itemID then

            name = Safe(
                S.GetItemInfo,
                c.itemID
            )

        elseif c.currencyID then

            local info = Safe(

                C_CurrencyInfo
                    and C_CurrencyInfo.GetCurrencyInfo,

                c.currencyID

            )

            name = info and info.name

        end

        if not IsSpark(name) then
            return false
        end

    end

    return true

end

-- ================================================================
-- MATERIAL DETAILS
--
-- Read the actual Blizzard crafting transaction.
-- ================================================================

local function MaterialState(form)

    local plan =
        Safe(S.GetSlotPlan, form)

    local issues = {}

    local spark = false

    if type(plan) ~= "table" then

        return nil, {

            {

                name = "Material information",

                value = "Unavailable",

                color = ORANGE

            }

        }, false

    end

    for _, slot in ipairs(plan) do

        if not slot.retained then

            spark =
                spark or SparkSlot(slot)

            if slot.complete ~= true then

                local value = "Check manually"

                if slot.complete == false then

                    value = "Not provided"

                    if type(slot.allocated) == "number"

                        and type(slot.required) == "number"

                        and slot.required > 0 then

                        value =
                            slot.allocated ..
                            "/" ..
                            slot.required

                    end

                end

                issues[#issues + 1] = {

                    name =
                        slot.name or "Reagent",

                    value = value,

                    color =
                        slot.complete == false
                        and RED
                        or ORANGE

                }

            end

            if slot.lowQuality

                or slot.qualityUnknown then

                issues[#issues + 1] = {

                    name =
                        slot.name or "Reagent",

                    value =
                        slot.lowQuality
                        and "Low quality"
                        or "Check quality",

                    color = ORANGE

                }

            end

        end

    end

    local dependent = Safe(

        form.transaction.HasMissingDependentReagents,

        form.transaction

    )

    if dependent ~= false then

        issues[#issues + 1] = {

            name = "Reagent dependencies",

            value =
                dependent
                and "Missing"
                or "Unverified",

            color = ORANGE

        }

    end

    return plan, issues, spark

end

-- ================================================================
-- SMART SPARK INTEGRATION
--
-- Existing SmartSpark.lua validates:
-- Inventory
-- Required quantities
-- Native slot availability
-- Dependencies
-- Actual allocation
-- ================================================================

local originalSpark =
    SlashCmdList.NEWCRAFTSMARTSPARK

local function RunSpark(message)

    local form =
        S.GetCurrentForm()

    local e =
        U.GetEntry(form)

    if not e then

        if originalSpark then
            return originalSpark(message)
        end

        return

    end

    local _, _, spark =
        MaterialState(form)

    if not spark then

        Print(
            "No missing supported Spark detected."
        )

        return

    end

    WithEntry(

        form,

        e,

        originalSpark,

        message

    )

end

SlashCmdList.NEWCRAFTSMARTSPARK =
    RunSpark

-- ================================================================
-- SMART SHOPPING INTEGRATION
-- ================================================================

function U.Track()

    local form =
        S.GetCurrentForm()

    local e =
        U.GetEntry(form)

    if not e then
        return
    end

    local plan =
        MaterialState(form)

    if not plan then

        Print(
            "Material information unavailable."
        )

        return

    end

    WithEntry(

        form,

        e,

        S.TrackCurrentRecipe

    )

end

-- ================================================================
-- CONTACT CRAFTER
--
-- Open a whisper without sending an automatic message.
-- ================================================================

local function Contact()

    local form =
        S.GetCurrentForm()

    local e =
        U.GetEntry(form)

    if e

        and e.crafter

        and not InCombatLockdown() then

        if type(ChatFrame_SendTell) == "function" then

            ChatFrame_SendTell(
                e.crafter
            )

        else

            Print(
                "Contact: " ..
                e.crafter
            )

        end

    end

end

-- ================================================================
-- UI HELPERS
-- ================================================================

local function Backdrop(f, r, g, b, a)

    f:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    f:SetBackdropColor(
        r, g, b, a or 1
    )

    f:SetBackdropBorderColor(
        241/255,
        196/255,
        15/255,
        1
    )

end

local function Label(parent, font, x, y, width, text)

    local f = parent:CreateFontString(

        nil,

        "OVERLAY",

        font

    )

    f:SetPoint(

        "TOPLEFT",

        parent,

        "TOPLEFT",

        x,

        -y

    )

    f:SetWidth(width)

    f:SetJustifyH("LEFT")

    f:SetWordWrap(false)

    f:SetText(text or "")

    return f

end

local function Box(parent, x, y, w, h, r, g, b)

    local f = CreateFrame(

        "Frame",

        nil,

        parent,

        "BackdropTemplate"

    )

    f:SetPoint(

        "TOPLEFT",

        parent,

        "TOPLEFT",

        x,

        -y

    )

    f:SetSize(w,h)

    f:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8"

    })

    f:SetBackdropColor(
        r,g,b,1
    )

    return f

end

local function Button(parent, text, fn)

    local b = CreateFrame(

        "Button",

        nil,

        parent,

        "BackdropTemplate"

    )

    b:SetSize(292,34)

    Backdrop(
        b,
        0.15,0.12,0.035
    )

    b.label = b:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontNormal"

    )

    b.label:SetPoint("CENTER")

    b.label:SetText(text)

    b:SetScript(
        "OnClick",
        fn
    )

    b:SetScript(
        "OnEnter",
        function(self)

            if self:IsEnabled() then

                self:SetBackdropColor(
                    0.20,0.16,0.05,1
                )

            end

        end
    )

    b:SetScript(
        "OnLeave",
        function(self)

            self:SetBackdropColor(
                0.15,0.12,0.035,1
            )

        end
    )

    return b

end

local function At(f,p,x,y)

    f:ClearAllPoints()

    f:SetPoint(

        "TOPLEFT",

        p,

        "TOPLEFT",

        x,

        -y

    )

end

-- ================================================================
-- UNIVERSAL CRAFTING PANEL
-- ================================================================

local function CreatePanel(form)

    local p = CreateFrame(

        "Frame",

        "NewCraftUniversalRecipePanel",

        form,

        "BackdropTemplate"

    )

    p:SetSize(320,420)

    p:SetFrameStrata("DIALOG")

    p:SetClampedToScreen(true)

    Backdrop(
        p,
        0.035,0.035,0.047,0.98
    )

    -- ============================================================
    -- NC LOGO
    -- ============================================================

    local logo =
        p:CreateTexture(
            nil,
            "ARTWORK"
        )

    logo:SetSize(34,34)

    logo:SetPoint(
        "TOPLEFT",
        14,-12
    )

    logo:SetTexture(
        MEDIA .. "NCLogo"
    )

    Label(

        p,

        "GameFontNormalLarge",

        56,14,250,

        GOLD ..
        "NewCraft+" ..
        R

    )

    Label(

        p,

        "GameFontHighlightSmall",

        56,36,250,

        GRAY ..
        "Craft smarter. Pay less." ..
        R

    )

    local line =
        p:CreateTexture(
            nil,
            "ARTWORK"
        )

    line:SetColorTexture(
        0.40,0.33,0.10,1
    )

    line:SetPoint(
        "TOPLEFT",
        14,-58
    )

    line:SetPoint(
        "TOPRIGHT",
        -14,-58
    )

    line:SetHeight(1)

    -- ============================================================
    -- RECIPE INFORMATION
    -- ============================================================

    p.icon = p:CreateTexture(
        nil,
        "ARTWORK"
    )

    p.icon:SetSize(40,40)

    p.icon:SetPoint(
        "TOPLEFT",
        14,-70
    )

    p.name = Label(

        p,

        "GameFontNormal",

        64,72,242,

        ""

    )

    p.kind = Label(

        p,

        "GameFontHighlightSmall",

        64,94,242,

        ""

    )

    -- ============================================================
    -- RECOMMENDED CRAFTER
    -- ============================================================

    local c = Box(

        p,

        14,121,

        292,65,

        0.09,0.09,0.11

    )

    Label(

        c,

        "GameFontHighlightSmall",

        9,8,274,

        GRAY ..
        "RECOMMENDED CRAFTER" ..
        R

    )

    p.crafter = Label(

        c,

        "GameFontNormal",

        9,25,200,

        ""

    )

    p.availability = Label(

        c,

        "GameFontHighlightSmall",

        211,27,72,

        ""

    )

    p.availability:SetJustifyH(
        "RIGHT"
    )

    p.match = Label(

        c,

        "GameFontHighlightSmall",

        9,45,274,

        ""

    )

    -- ============================================================
    -- CUSTOM CRAFT PRICE
    -- ============================================================

    local price = Box(

        p,

        14,196,

        292,72,

        0.13,0.11,0.065

    )

    Label(

        price,

        "GameFontNormal",

        9,9,274,

        GOLD ..
        "CUSTOM CRAFT" ..
        R

    )

    Label(

        price,

        "GameFontHighlight",

        9,29,274,

        ORANGE ..
        "Commission: Ask crafter" ..
        R

    )

    Label(

        price,

        "GameFontHighlightSmall",

        9,50,274,

        GRAY ..
        "Price and quality not verified." ..
        R

    )

    -- ============================================================
    -- MATERIAL DETAILS
    -- ============================================================

    Label(

        p,

        "GameFontNormalSmall",

        14,279,292,

        GOLD ..
        "MATERIAL DETAILS" ..
        R

    )

    p.rows = {}

    for i = 1,6 do

        local row = Box(

            p,

            14,298,

            292,18,

            0.09,0.09,0.11

        )

        row.name = Label(

            row,

            "GameFontHighlightSmall",

            5,3,175,

            ""

        )

        row.value = Label(

            row,

            "GameFontHighlightSmall",

            185,3,102,

            ""

        )

        row.value:SetJustifyH(
            "RIGHT"
        )

        p.rows[i] = row

    end

    p.note = Label(

        p,

        "GameFontHighlightSmall",

        14,298,292,

        ""

    )

    p.note:SetWordWrap(true)

    -- ============================================================
    -- FINAL ORDER STATUS
    -- ============================================================

    p.status = Box(

        p,

        14,330,

        292,39,

        0.13,0.11,0.065

    )

    p.statusTitle = Label(

        p.status,

        "GameFontNormal",

        5,5,282,

        ORANGE ..
        "PRICE NOT CONFIRMED" ..
        R

    )

    p.statusTitle:SetJustifyH(
        "CENTER"
    )

    local statusText = Label(

        p.status,

        "GameFontHighlightSmall",

        5,22,282,

        "Agree on price before placing order."

    )

    statusText:SetJustifyH(
        "CENTER"
    )

    -- ============================================================
    -- ACTION BUTTONS
    -- ============================================================

    p.spark = Button(

        p,

        "Insert Spark",

        function()

            RunSpark("insert")

        end

    )

    p.contact = Button(

        p,

        "Contact Crafter",

        Contact

    )

    p.track = Button(

        p,

        "Track Materials",

        U.Track

    )

    -- ============================================================
    -- COMPLETE MATERIAL TOOLTIP
    -- ============================================================

    p:EnableMouse(true)

    p:SetScript(
        "OnEnter",
        function(self)

            if not self.issues

                or #self.issues <= 6 then

                return

            end

            GameTooltip:SetOwner(
                self,
                "ANCHOR_RIGHT"
            )

            GameTooltip:SetText(
                "Material Details"
            )

            for _, issue in ipairs(self.issues) do

                GameTooltip:AddDoubleLine(

                    issue.name,

                    issue.color ..
                    issue.value ..
                    R

                )

            end

            GameTooltip:Show()

        end
    )

    p:SetScript(
        "OnLeave",
        function()

            if GameTooltip:IsOwned(p) then

                GameTooltip:Hide()

            end

        end
    )

    p:Hide()

    return p

end

-- ================================================================
-- WINDOW SCALE & POSITION
--
-- Reuse current Window Scale and saved main panel position.
-- ================================================================

local function Place(p, form, height)

    if p:GetHeight() ~= height then

        p:SetHeight(height)

    end

    local db =
        NewCraftOrderPlusDB or {}

    local d =
        db.visual95 or {}

    local requested = math.max(

        75,

        math.min(
            125,
            tonumber(d.scale) or 100
        )

    ) / 100

    local parentScale =
        form:GetEffectiveScale()

    local uiScale =
        UIParent:GetEffectiveScale()

    local scale = math.min(

        requested,

        (UIParent:GetWidth() - 24)
            * uiScale
            / (320 * parentScale),

        (UIParent:GetHeight() - 24)
            * uiScale
            / (height * parentScale)

    )

    if scale > 0

        and math.abs(
            p:GetScale() - scale
        ) > 0.001 then

        p:SetScale(scale)

    end

    local saved =

        db.dashboard92

        and db.dashboard92.positions

        and db.dashboard92.positions
            .NewCraftOrderPlusPanel

    local point =
        "TOPLEFT"

    local relative =
        _G.ProfessionsCustomerOrdersFrame
        or form

    local relativePoint =
        "TOPRIGHT"

    local x,y = 4,0

    if type(saved) == "table"

        and type(saved.x) == "number"

        and type(saved.y) == "number" then

        local ratio =
            uiScale
            / p:GetEffectiveScale()

        point = "CENTER"

        relative = UIParent

        relativePoint = "CENTER"

        x =
            (saved.x - 0.5)
            * UIParent:GetWidth()
            * ratio

        y =
            (saved.y - 0.5)
            * UIParent:GetHeight()
            * ratio

    end

    local a,b,c,ox,oy =
        p:GetPoint(1)

    if a ~= point

        or b ~= relative

        or c ~= relativePoint

        or math.abs((ox or 0) - x) > 0.1

        or math.abs((oy or 0) - y) > 0.1 then

        p:ClearAllPoints()

        p:SetPoint(

            point,

            relative,

            relativePoint,

            x,y

        )

    end

end

-- ================================================================
-- REFRESH UNIVERSAL PANEL
-- ================================================================

function U.Refresh()

    if InCombatLockdown() then
        return
    end

    local form =
        S.GetCurrentForm()

    local e =
        U.GetEntry(form)

    if not e

        or form.pendingOrderPlacement then

        if panel then
            panel:Hide()
        end

        return

    end

    -- Never display two crafting panels.

    local original =
        _G.NewCraftOrderPlusPanel

    if original and original:IsVisible() then

        if panel then
            panel:Hide()
        end

        return

    end

    if not panel then

        panel = CreatePanel(form)

    end

    local p = panel

    -- ============================================================
    -- ITEM
    -- ============================================================

    p.name:SetText(

        PURPLE ..
        e.name ..
        R

    )

    p.kind:SetText(

        GRAY ..

        e.profession ..

        (
            form.order.isRecraft

            and " - Recraft"

            or " - New Craft"
        ) ..

        R

    )

    p.icon:SetTexture(
        e.icon
    )

    -- ============================================================
    -- CRAFTER
    -- ============================================================

    p.crafter:SetText(

        e.crafter

        or "No configured crafter"

    )

    local A =
        NC.Availability

    local status =

        e.crafter

        and A

        and Safe(
            A.GetStatus,
            e.crafter
        )

    local color =

        A

        and A.Colors

        and A.Colors[status]

        or "999999"

    p.availability:SetText(

        e.crafter

        and (
            "|cFF" ..
            color ..
            (status or "UNKNOWN") ..
            R
        )

        or ""

    )

    if NC.Community then

        NC.Community.Hint(

            p.availability,

            e.crafter

            and (status or "UNKNOWN")

            or nil

        )

    end

    p.match:SetText(

        e.learned

        and (
            GREEN ..
            "Learned in recipe scan" ..
            R
        )

        or (
            ORANGE ..
            "Profession match only" ..
            R
        )

    )

    if not e.crafter then

        p.match:SetText(

            GRAY ..
            "No profession match available" ..
            R

        )

    end

    -- ============================================================
    -- MATERIAL DETAILS
    -- ============================================================

    local plan, issues, spark =
        MaterialState(form)

    p.issues = issues

    local y = 298

    for i,row in ipairs(p.rows) do

        local issue = issues[i]

        if issue then

            At(
                row,
                p,
                14,
                y
            )

            row.name:SetText(
                issue.name
            )

            row.value:SetText(

                issue.color ..
                issue.value ..
                R

            )

            row:Show()

            y = y + 21

        else

            row:Hide()

        end

    end

    p.note:Hide()

    if #issues == 0 then

        At(p.note,p,14,y)

        p.note:SetText(

            GREEN ..
            "Required material checks passed." ..
            R

        )

        p.note:Show()

        y = y + 20

    elseif #issues > #p.rows then

        At(p.note,p,14,y)

        p.note:SetText(

            GRAY ..
            "+" ..
            (#issues - #p.rows) ..
            " more - hover over panel" ..
            R

        )

        p.note:Show()

        y = y + 20

    end

    -- ============================================================
    -- PRICE STATUS
    -- ============================================================

    y = y + 5

    At(p.status,p,14,y)

    y = y + 46

    -- ============================================================
    -- SMART SPARK
    -- ============================================================

    p.spark:SetShown(
        spark == true
    )

    if spark then

        At(p.spark,p,14,y)

        y = y + 40

    end

    -- ============================================================
    -- CONTACT CRAFTER
    -- ============================================================

    At(p.contact,p,14,y)

    p.contact:SetEnabled(
        e.crafter ~= nil
    )

    y = y + 40

    -- ============================================================
    -- SMART SHOPPING
    -- ============================================================

    At(p.track,p,14,y)

    p.track:SetEnabled(
        plan ~= nil
    )

    p.track.label:SetText(

        S.IsShoppingTracked(form)

        and "Refresh Shopping List"

        or "Track Materials"

    )

    y = y + 34 + 14

    -- ============================================================
    -- DYNAMIC WINDOW HEIGHT
    -- ============================================================

    Place(
        p,
        form,
        y
    )

    p:Show()

end

-- ================================================================
-- RECIPE SCANNER - CRAFTER VERIFICATION
-- ================================================================

local function RegisteredPlayer()

    local A =
        NC.Availability

    local name =
        A and Safe(A.GetPlayerName)

    for _, contact in ipairs(
        NC.GetCatalogContacts()
    ) do

        if Key(contact) == Key(name)

            and Key(name) ~= "" then

            return contact

        end

    end

end

-- ================================================================
-- RECIPE SCANNER
--
-- Only scan your own open profession.
-- Do not scan another player's linked profession.
-- ================================================================

function U.Scan()

    local crafter =
        RegisteredPlayer()

    if not crafter then

        Print(
            "Recipe Scanner is available to registered crafters only."
        )

        return

    end

    local f =
        _G.ProfessionsFrame

    if not f

        or not f:IsVisible()

        or (
            f.CraftingPage
            and not f.CraftingPage:IsVisible()
        ) then

        Print(
            "Open your own profession window first."
        )

        return

    end

    if Safe(T.IsTradeSkillLinked) ~= false

        or Safe(T.IsTradeSkillGuild) ~= false

        or Safe(T.IsNPCCrafting) ~= false then

        Print(
            "Cannot scan a linked, guild or NPC profession."
        )

        return

    end

    if Safe(T.IsTradeSkillReady) ~= true then

        Print(
            "Profession data is not ready."
        )

        return

    end

    local base =
        Safe(T.GetBaseProfessionInfo)

    local profession =
        Profession(base)

    if not profession

        or not Crafters(profession)[crafter] then

        Print(
            "This profession is not configured for this crafter."
        )

        return

    end

    local ids =
        Safe(T.GetAllRecipeIDs)

    if type(ids) ~= "table"

        or #ids == 0 then

        Print(
            "Recipe data is not ready. Try again."
        )

        return

    end

    local learned = {}

    local total = 0

    local count = 0

    local incomplete = false

    for _, raw in ipairs(ids) do

        local id =
            tonumber(raw)

        local info =

            id

            and Safe(
                T.GetRecipeInfo,
                id
            )

        if not info

            or type(info.learned) ~= "boolean" then

            incomplete = true

        else

            total = total + 1

            if info.learned

                and not info.isDummyRecipe then

                learned[id] = true

                count = count + 1

            end

        end

    end

    -- Never replace a previous scan with incomplete data.

    if incomplete then

        Print(
            "Recipe data is still loading. Previous scan preserved."
        )

        return

    end

    local scans = DB()

    if not scans then

        Print(
            "SavedVariables unavailable."
        )

        return

    end

    scans[crafter] =
        scans[crafter] or {}

    scans[crafter][profession] =
        learned

    Print(

        GREEN ..

        profession ..

        ": " ..

        count ..

        " learned / " ..

        total ..

        " visible recipes." ..

        R

    )

    Print(
        "Use /nco recipeexport to export the combined scanner data."
    )

end

-- ================================================================
-- RECIPE EXPORT HELPERS
-- ================================================================

local function SortedKeys(t)

    local keys = {}

    for k in pairs(t or {}) do

        keys[#keys + 1] = k

    end

    table.sort(keys)

    return keys

end

local function ExportText()

    local merged = {}

    for _, source in ipairs({

        NC.UniversalRecipeKnowledge or {},

        DB() or {}

    }) do

        for crafter, professions in pairs(source) do

            merged[crafter] =
                merged[crafter] or {}

            for profession, ids in pairs(professions) do

                merged[crafter][profession] =
                    ids

            end

        end

    end

    local lines = {

        "local ADDON_NAME, NC = ...",

        "NC.UniversalRecipeKnowledge = {"

    }

    for _, name in ipairs(
        SortedKeys(merged)
    ) do

        lines[#lines + 1] =

            "    [" ..

            string.format("%q",name) ..

            "] = {"

        for _, prof in ipairs(
            SortedKeys(merged[name])
        ) do

            lines[#lines + 1] =

                "        [" ..

                string.format("%q",prof) ..

                "] = {"

            local group = {}

            for _, id in ipairs(

                SortedKeys(
                    merged[name][prof]
                )

            ) do

                if type(id) == "number"

                    and id > 0

                    and id % 1 == 0

                    and merged[name][prof][id] == true then

                    group[#group + 1] =

                        "[" ..
                        id ..
                        "] = true,"

                    if #group == 6 then

                        lines[#lines + 1] =

                            "            " ..

                            table.concat(
                                group,
                                " "
                            )

                        group = {}

                    end

                end

            end

            if #group > 0 then

                lines[#lines + 1] =

                    "            " ..

                    table.concat(
                        group,
                        " "
                    )

            end

            lines[#lines + 1] =
                "        },"

        end

        lines[#lines + 1] =
            "    },"

    end

    lines[#lines + 1] = "}"

    return table.concat(
        lines,
        "\n"
    )

end

-- ================================================================
-- RECIPE SCANNER EXPORT WINDOW
-- ================================================================

function U.Export()

    if not RegisteredPlayer() then

        Print(
            "Recipe export is available to registered crafters only."
        )

        return

    end

    if not exportFrame then

        local f = CreateFrame(

            "Frame",

            "NewCraftRecipeExportFrame",

            UIParent,

            "BackdropTemplate"

        )

        f:SetSize(610,440)

        f:SetPoint("CENTER")

        f:SetFrameStrata("DIALOG")

        f:SetClampedToScreen(true)

        Backdrop(
            f,
            0.035,0.035,0.047,0.98
        )

        Label(

            f,

            "GameFontNormalLarge",

            14,14,570,

            GOLD ..
            "NewCraft Recipe Scanner - Export" ..
            R

        )

        Label(

            f,

            "GameFontHighlightSmall",

            14,40,580,

            "CTRL+A / CTRL+C - replace UniversalRecipeData.lua with this code."

        )

        local sc = CreateFrame(

            "ScrollFrame",

            nil,

            f,

            "UIPanelScrollFrameTemplate"

        )

        sc:SetPoint(
            "TOPLEFT",
            14,-62
        )

        sc:SetPoint(
            "BOTTOMRIGHT",
            -30,54
        )

        local edit = CreateFrame(

            "EditBox",

            nil,

            sc

        )

        edit:SetMultiLine(true)

        edit:SetAutoFocus(false)

        edit:SetFontObject(
            ChatFontNormal
        )

        edit:SetWidth(555)

        sc:SetScrollChild(edit)

        f.edit = edit

        edit:SetScript(
            "OnEscapePressed",
            function(self)

                self:ClearFocus()

            end
        )

        local close = Button(

            f,

            "Close",

            function()

                f:Hide()

            end

        )

        At(close,f,14,396)

        f:SetScript(
            "OnHide",
            function()

                edit:ClearFocus()

            end
        )

        exportFrame = f

    end

    exportFrame:Show()

    exportFrame.edit:SetText(
        ExportText()
    )

    exportFrame.edit:SetFocus()

    exportFrame.edit:HighlightText()

end

-- ================================================================
-- SLASH COMMANDS
-- ================================================================

local previous =
    SlashCmdList.NEWCRAFTORDERPLUS

SlashCmdList.NEWCRAFTORDERPLUS =
    function(message,...)

        local cmd = (message or "")

            :lower()

            :match("^%s*(.-)%s*$")

        if cmd == "recipescan" then

            U.Scan()

        elseif cmd == "recipeexport" then

            U.Export()

        elseif cmd == "catalogstatus"

            or cmd == "catalog" then

            local pve,pvp =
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
                "Total verified recipes: " ..
                (pve + pvp)
            )

            Print(
                "Crafter contacts: " ..
                #NC.GetCatalogContacts()
            )

            Print(
                "Universal recipes: ENABLED (unpriced)"
            )

        elseif cmd == "universal" then

            local e = U.GetEntry(
                S.GetCurrentForm()
            )

            if e then

                Print(

                    e.recipeID ..

                    " | " ..

                    e.name ..

                    " | " ..

                    e.profession ..

                    " | " ..

                    (e.crafter or "No crafter")

                )

                Print(
                    "Commission: not verified"
                )

            else

                Print(
                    "Open a recipe outside the catalog first."
                )

            end

        elseif previous then

            previous(message,...)

        end

    end

-- ================================================================
-- INTEGRATION WITH EXISTING VISUAL TICKER
--
-- No additional repeating ticker.
-- ================================================================

local function Refresh()



    local ok,err =
        pcall(U.Refresh)

    if not ok then

        if panel then

            panel:Hide()

        end

        if lastError ~= tostring(err) then

            lastError = tostring(err)

            Print(

                RED ..

                "Universal UI: " ..

                lastError ..

                R

            )

        end

    else

        lastError = nil

    end

end

if V

    and type(V.Refresh) == "function" then

    hooksecurefunc(

        V,

        "Refresh",

        Refresh

    )

end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local events =
    CreateFrame("Frame")

events:RegisterEvent(
    "PLAYER_LOGIN"
)

events:SetScript(
    "OnEvent",
    function(self)

        self:UnregisterEvent(
            "PLAYER_LOGIN"
        )

        C_Timer.After(
            2,
            function()

                Refresh()

                -- NEWCRAFT CLEAN STARTUP

            end
        )

    end
)