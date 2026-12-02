local ADDON_NAME, NC = ...

-- ================================================================
-- NEWCRAFT+
-- UNIVERSAL RECIPE POLISH v0.9.7
-- ================================================================

local U = NC.UniversalRecipes
local S = NC.Shopping
local V = NC.VisualIdentity

if not U or not S or not V then
    return
end

local VERSION = NC.Config.Version

local GOLD = "|cFFF1C40F"
local WHITE = "|cFFFFFFFF"
local GREEN = "|cFF55DD88"
local ORANGE = "|cFFFFB74D"
local RED = "|cFFFF6666"
local R = "|r"

local MEDIA =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\"

local selected = {}
local hooked = {}
local errors = {}

local count = 0
local visualCount = 0
local lastVisual = -100

local pending = false
local recovery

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

local function Safe(key, fn, ...)

    local ok, result = pcall(fn, ...)

    if not ok then

        local message = tostring(result)

        if errors[key] ~= message then

            errors[key] = message

            Print(
                RED ..
                key ..
                ": " ..
                message ..
                R
            )

        end

        return false

    end

    errors[key] = nil

    return true, result

end

local function Key(s)

    return type(s) == "string"

        and s:gsub("[%s']", "")
            :gsub("’", "")
            :lower()

        or ""

end

local function Current()

    local f = S.GetCurrentForm()

    if f
        and f.order
        and not f.pendingOrderPlacement
        and not f.committed then

        return f

    end

end

local function Panel()

    return _G.NewCraftUniversalRecipePanel

end

local function Hide()

    local p = Panel()

    if p then
        p:Hide()
    end

end

-- ================================================================
-- LEARNED RECIPE DATABASE
-- ================================================================

local function Known(name, prof, id)

    local db = NewCraftOrderPlusDB

    local scans =
        db
        and db.universal97
        and db.universal97.scans

    local localChar =
        scans and scans[name]

    local shared =
        NC.UniversalRecipeKnowledge
        and NC.UniversalRecipeKnowledge[name]

    local data =

        (localChar and localChar[prof])

        or (shared and shared[prof])

    return type(data) == "table"
        and data[id] == true

end

-- ================================================================
-- MULTIPLE CRAFTER SUPPORT
-- ================================================================

local function Choices(e)

    local list = {}
    local seen = {}

    local function Add(name)

        local key = Key(name)

        if key ~= ""
            and not seen[key] then

            seen[key] = true

            list[#list + 1] = name

        end

    end

    -- Preserve the original recommended crafter
    -- when the recipe scanner confirms the recipe.

    if e.crafter and e.learned then
        Add(e.crafter)
    end

    local rest = {}

    for _, name in ipairs(
        NC.GetCatalogContacts()
    ) do

        if Known(
            name,
            e.profession,
            e.recipeID
        ) then

            rest[#rest + 1] = name

        end

    end

    table.sort(rest)

    for _, name in ipairs(rest) do
        Add(name)
    end

    -- If no learned recipe exists, retain the
    -- original profession-based recommendation.

    if #list == 0 then
        Add(e.crafter)
    end

    return list

end

-- ================================================================
-- UNIVERSAL ENTRY INTEGRATION
-- ================================================================

local originalEntry = U.GetEntry

function U.GetEntry(form)

    local e = originalEntry(form)

    if not e then
        return
    end

    local list = Choices(e)

    local key =
        e.profession ..
        ":" ..
        e.recipeID

    local index = 1

    for i, name in ipairs(list) do

        if name == selected[key] then

            index = i

            break

        end

    end

    e.crafter = list[index]

    e.learned =

        e.crafter

        and Known(
            e.crafter,
            e.profession,
            e.recipeID
        )

        or false

    e.NCChoices = list
    e.NCChoiceIndex = index
    e.NCChoiceKey = key

    return e

end

-- ================================================================
-- CHANGE CRAFTER
-- ================================================================

local function Cycle()

    if InCombatLockdown() then
        return
    end

    local e = U.GetEntry(Current())

    if not e
        or #e.NCChoices < 2 then

        return

    end

    selected[e.NCChoiceKey] =

        e.NCChoices[
            e.NCChoiceIndex % #e.NCChoices + 1
        ]

    U.Refresh()

end

-- ================================================================
-- COMMISSION
-- ================================================================

local function Amount(money)

    if not money
        or not money.GetAmount then

        return nil

    end

    local ok, n = pcall(
        money.GetAmount,
        money
    )

    if ok

        and not (
            issecretvalue
            and issecretvalue(n)
        )

        and type(n) == "number"
        and n >= 0
        and n < math.huge then

        return n

    end

end

-- ================================================================
-- PERSONAL ORDER STATE
--
-- Only validate the recipient.
-- Never claim an unverified commission is correct.
-- ================================================================

local function IsPrepared(f, e)

    local r = f.OrderRecipientTarget

    return e.crafter

        and f.order.orderType ==
            Enum.CraftingOrderType.Personal

        and r
        and r.GetText

        and Key(r:GetText()) ==
            Key(e.crafter)

end

-- ================================================================
-- PREPARE PERSONAL ORDER
--
-- Preserve manually entered commission.
-- Do not assign any catalog price.
-- Do not set minimum quality.
-- Never submit the order automatically.
-- ================================================================

local function Prepare()

    if InCombatLockdown() then
        return
    end

    local f = Current()

    local e = U.GetEntry(f)

    if not e or not e.crafter then
        return
    end

    local r =
        f.OrderRecipientTarget

    local money =

        f.PaymentContainer

        and f.PaymentContainer.TipMoneyInputFrame

    local amount = Amount(money)

    if not r

        or not r.SetText
        or not f.SetOrderRecipient
        or amount == nil
        or not money.SetAmount then

        Print(

            ORANGE ..

            "Cannot safely prepare order. Enter recipient manually." ..

            R

        )

        return

    end

    local ok = Safe(

        "Prepare Personal Order",

        function()

            if f.order.orderType ~=
                Enum.CraftingOrderType.Personal then

                f:SetOrderRecipient(
                    Enum.CraftingOrderType.Personal
                )

            end

            r:SetText(e.crafter)

            if r.ClearFocus then
                r:ClearFocus()

                if r.SetCursorPosition then
                    r:SetCursorPosition(0)
                end
            end

            local dropdown =
                f.OrderRecipientDropdown

            if dropdown
                and dropdown.GenerateMenu then

                dropdown:GenerateMenu()

            end

        end

    )

    -- Restore ONLY the original amount if Blizzard
    -- changes it while switching the order type.

    local preserved = Safe(

        "Preserve commission",

        function()

            money =

                f.PaymentContainer

                and f.PaymentContainer.TipMoneyInputFrame

            if not money
                or not money.SetAmount then

                error("Commission input unavailable.")

            end

            if Amount(money) ~= amount then
                money:SetAmount(amount)
            end

            if f.UpdateTotalPrice then
                f:UpdateTotalPrice()
            end

            if f.UpdateListOrderButton then
                f:UpdateListOrderButton()
            end

            if Amount(money) ~= amount then

                error("Verify commission manually.")

            end

        end

    )

    if ok
        and preserved
        and IsPrepared(f,e) then

        Print(

            GREEN ..

            "Personal Order prepared." ..

            R ..

            " Verify agreed commission and quality."

        )

    else

        Print(

            ORANGE ..

            "Verify recipient and commission manually." ..

            R

        )

    end

    U.Refresh()

end

-- ================================================================
-- NEWCRAFT BUTTON ICONS
-- ================================================================

local function Icon(name, text)

    return

        "|T" ..

        MEDIA ..

        name ..

        ":16:16:0:0|t " ..

        text

end

-- ================================================================
-- UI POSITION HELPERS
-- ================================================================

local function At(f, p, y)

    local a,b,c,x,old =
        f:GetPoint(1)

    if a ~= "TOPLEFT"

        or b ~= p
        or c ~= "TOPLEFT"
        or x ~= 14
        or old ~= -y then

        f:ClearAllPoints()

        f:SetPoint(

            "TOPLEFT",

            p,

            "TOPLEFT",

            14,

            -y

        )

    end

end

local function Text(f, s)

    if f:GetText() ~= s then
        f:SetText(s)
    end

end

-- ================================================================
-- BUTTON COLORS
-- ================================================================

local function Paint(b, kind)

    if kind == "green" then

        b:SetBackdropColor(
            0.06,0.19,0.12,1
        )

        b:SetBackdropBorderColor(
            0.33,0.87,0.53,1
        )

    else

        b:SetBackdropColor(
            0.15,0.12,0.035,1
        )

        b:SetBackdropBorderColor(
            241/255,
            196/255,
            15/255,
            1
        )

    end

end

-- ================================================================
-- NEW ACTION BUTTON
-- ================================================================

local function NewButton(p, fn)

    local b = CreateFrame(

        "Button",

        nil,

        p,

        "BackdropTemplate"

    )

    b:SetSize(292,34)

    b:SetBackdrop({

        bgFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeFile =
            "Interface\\Buttons\\WHITE8X8",

        edgeSize = 1

    })

    b.label = b:CreateFontString(

        nil,

        "OVERLAY",

        "GameFontNormal"

    )

    b.label:SetPoint("CENTER")

    b:SetScript("OnClick",fn)

    Paint(b)

    return b

end

-- ================================================================
-- UNIVERSAL PANEL POLISH
-- ================================================================

local function Polish(p, f, e)

    -- Create additional controls only once.

    if not p.NC97Prepare then

        p.NC97Prepare =
            NewButton(p,Prepare)

        p.NC97Select =
            NewButton(p,Cycle)

        p.NC97Select:SetHeight(26)

        -- Preserve original shopping hover handlers.

        p.NC97TrackLeave =
            p.track:GetScript("OnLeave")

        p.track:SetScript(

            "OnLeave",

            function(self,...)

                if self.NC97Collected then

                    Paint(self,"green")

                elseif p.NC97TrackLeave then

                    p.NC97TrackLeave(self,...)

                end

            end

        )

        p.NC97TrackEnter =
            p.track:GetScript("OnEnter")

        p.track:SetScript(

            "OnEnter",

            function(self,...)

                if self.NC97Collected then

                    Paint(self,"green")

                elseif p.NC97TrackEnter then

                    p.NC97TrackEnter(self,...)

                end

            end

        )

    end

    -- ============================================================
    -- WHITE CRAFTER NAME
    -- ============================================================

    Text(

        p.crafter,

        WHITE ..

        (
            e.crafter

            or "No configured crafter"
        ) ..

        R

    )

    -- ============================================================
    -- COMPACT PRICE STATUS
    -- ============================================================

    p.status:SetHeight(34)

    local _,_,_,_,offset =
        p.status:GetPoint(1)

    local y =
        -(offset or -330) + 40

    -- ============================================================
    -- CRAFTER SELECTION
    -- ============================================================

    if #e.NCChoices > 1 then

        p.NC97Select:Show()

        At(p.NC97Select,p,y)

        Text(

            p.NC97Select.label,

            Icon(

                "NCAvailability",

                "Change Crafter (" ..

                e.NCChoiceIndex ..

                "/" ..

                #e.NCChoices ..

                ")"

            )

        )

        y = y + 32

    else

        p.NC97Select:Hide()

    end

    -- ============================================================
    -- SMART SPARK
    -- ============================================================

    if p.spark:IsShown() then

        At(p.spark,p,y)

        Text(

            p.spark.label,

            Icon(
                "NCSpark",
                "Insert Spark"
            )

        )

        y = y + 40

    end

    -- ============================================================
    -- CONTACT CRAFTER
    -- ============================================================

    At(p.contact,p,y)

    Text(

        p.contact.label,

        Icon(
            "NCNotifications",
            "Contact Crafter"
        )

    )

    y = y + 40

    -- ============================================================
    -- PREPARE PERSONAL ORDER
    -- ============================================================

    local b = p.NC97Prepare

    At(b,p,y)

    b:SetEnabled(
        e.crafter ~= nil
    )

    local ready =
        IsPrepared(f,e)

    Text(

        b.label,

        ready

        and GREEN ..
            "Personal Order Prepared" ..
            R

        or Icon(

            "NCProtection",

            "Prepare Personal Order"

        )

    )

    Paint(
        b,
        ready and "green" or nil
    )

    b:Show()

    y = y + 40

    -- ============================================================
    -- SMART SHOPPING
    -- ============================================================

    if NC.LayoutOrderRecovery then

        y = NC.LayoutOrderRecovery(
            p,
            y,
            14,
            34,
            6
        )

    end

    At(p.track,p,y)

    local collected =

        type(p.issues) == "table"

        and #p.issues == 0

    p.track.NC97Collected =
        collected

    if collected then

        Text(

            p.track.label,

            GREEN ..

            "All Materials Collected" ..

            R

        )

        Paint(
            p.track,
            "green"
        )

        p.track:Disable()

    else

        local tracked =

            S.IsShoppingTracked(f)

        Text(

            p.track.label,

            Icon(

                "NCShopping",

                tracked

                and "Refresh Shopping List"

                or "Track Materials"

            )

        )

        Paint(p.track)

    end

    -- ============================================================
    -- DYNAMIC PANEL HEIGHT
    -- ============================================================

    p:SetHeight(y + 48)

    -- Ensure the expanded panel fits the screen.

    local max =

        (UIParent:GetHeight() - 24) *

        UIParent:GetEffectiveScale() /

        (
            p:GetHeight() *
            f:GetEffectiveScale()
        )

    if max > 0
        and p:GetScale() > max then

        p:SetScale(max)

    end

end

-- ================================================================
-- UNIVERSAL REFRESH
-- ================================================================

local originalUniversal =
    U.Refresh

function U.Refresh(...)

    if InCombatLockdown() then
        return
    end

    count = count + 1

    local f = Current()

    local e =
        f and U.GetEntry(f)

    if not e then

        Hide()

        return

    end

    -- Verified catalog recipes continue to use
    -- the original NewCraft+ panel.

    local original =
        _G.NewCraftOrderPlusPanel

    if original
        and original:IsShown() then

        original:Hide()

    end

    originalUniversal(...)

    local p = Panel()

    if p and p:IsVisible() then

        Polish(
            p,
            f,
            e
        )

    end

end

local function RefreshUniversal()

    if not Safe(

        "Universal refresh",

        U.Refresh

    ) then

        Hide()

    end

end

-- ================================================================
-- SHARED VISUAL REFRESH
--
-- Dashboard + Visual Identity + Universal Recipes
-- + Default Layout.
-- ================================================================

local originalVisual =
    V.Refresh

function V.Refresh(...)

    if InCombatLockdown() then
        return
    end

    if V.NC97Shared

        and NC.CustomerDashboard

        and NC.CustomerDashboard.RefreshVisuals then

        Safe(

            "Dashboard refresh",

            NC.CustomerDashboard.RefreshVisuals

        )

    end

    local before = count

    if Safe(

        "Visual refresh",

        originalVisual,

        ...

    ) then

        lastVisual = GetTime()

        visualCount =
            visualCount + 1

    end

    -- Compatibility with the previous secure hook.
    -- Never refresh Universal twice in the same cycle.

    if before == count then

        RefreshUniversal()

    end

    if V.NC97Shared

        and NC.RefreshLayoutDefaults then

        Safe(

            "Default layout",

            NC.RefreshLayoutDefaults

        )

    end

    if NC.Config then



    end

end

-- ================================================================
-- DEFERRED REFRESH
-- ================================================================

local function Schedule()

    if pending then
        return
    end

    pending = true

    C_Timer.After(

        0,

        function()

            pending = false

            if not InCombatLockdown() then

                RefreshUniversal()

            end

        end

    )

end

-- ================================================================
-- BLIZZARD CRAFTING ORDERS HOOKS
-- ================================================================

local function Install()

    local root =
        _G.ProfessionsCustomerOrdersFrame

    local f =
        root and root.Form

    if not f
        or hooked[f] then

        return

    end

    hooked[f] = true

    f:HookScript(

        "OnShow",

        Schedule

    )

    f:HookScript(

        "OnHide",

        Hide

    )

    if type(f.Init) == "function" then

        hooksecurefunc(

            f,

            "Init",

            Schedule

        )

    end

    if type(f.SetRecraftItemGUID) ==
        "function" then

        hooksecurefunc(

            f,

            "SetRecraftItemGUID",

            Schedule

        )

    end

    Schedule()

end

-- ================================================================
-- VISUAL RECOVERY
--
-- Only start a recovery ticker if the regular
-- visual update loop fails during initialization.
-- ================================================================

local function Recover()

    if InCombatLockdown() then
        return
    end

    Install()

    V.Refresh()

end

-- ================================================================
-- DIAGNOSTIC COMMAND
-- ================================================================

SLASH_NEWCRAFTUNIVERSALUI1 =
    "/ncuniversalui"

SlashCmdList.NEWCRAFTUNIVERSALUI =
    function()

        Install()

        V.Refresh()

        local f = Current()

        local e =
            f and U.GetEntry(f)

        local p = Panel()

        Print(

            "Version: " ..

            VERSION ..

            " | Visual refreshes: " ..

            visualCount ..

            " | Universal refreshes: " ..

            count

        )

        Print(

            "Recovery ticker: " ..

            (

                recovery

                and "ACTIVE"

                or "NOT NEEDED"

            )

        )

        if e then

            Print(

                e.name ..

                " | " ..

                (e.crafter or "No crafter") ..

                " | Candidates: " ..

                #e.NCChoices

            )

        end

        Print(

            "Universal panel visible: " ..

            (

                p and p:IsVisible()

                and "YES"

                or "NO"

            )

        )

    end

-- ================================================================
-- INITIALIZATION
-- ================================================================

local events =
    CreateFrame("Frame")

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")

events:SetScript(

    "OnEvent",

    function(self,event,addon)

        if event == "PLAYER_LOGIN" then

            self:UnregisterEvent(
                "PLAYER_LOGIN"
            )

            Install()

            C_Timer.After(

                4,

                function()

                    if visualCount < 2

                        or GetTime() - lastVisual > 1.5 then

                        Recover()

                        if not recovery then

                            recovery = C_Timer.NewTicker(

                                1,

                                function()

                                    if GetTime() -
                                        lastVisual >= 1.5 then

                                        Recover()

                                    end

                                end

                            )

                        end

                    end

                end

            )

        elseif event == "ADDON_LOADED"

            and addon ==
                "Blizzard_ProfessionsCustomerOrders" then

            Install()

        elseif event == "BAG_UPDATE_DELAYED"

            and Current() then

            Schedule()

        elseif event == "PLAYER_REGEN_ENABLED" then

            Install()

            V.Refresh()

        end

    end

)