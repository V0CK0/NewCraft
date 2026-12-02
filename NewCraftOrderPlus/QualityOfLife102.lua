local ADDON_NAME, NC = ...

local S = NC.Shopping
local AH = NC.AuctionHouse

if not S or not AH then
    return
end

-- ================================================================
-- NEWCRAFT+ 1.0.2
-- SHOPPING PROGRESS AND RECIPE QUEUE
-- ================================================================

local GOLD = "|cFFF1C40F"
local RESET = "|r"

local WHITE =
    "Interface\\Buttons\\WHITE8X8"

local function Print(message)

    print(
        GOLD ..
        "[NewCraft+] " ..
        RESET ..
        tostring(message)
    )

end

local function Busy()

    if InCombatLockdown() then
        return true
    end

    if S.IsQueuePurchaseBusy
        and S.IsQueuePurchaseBusy() then

        return true

    end

    local auction = _G.AuctionHouseFrame

    return auction
        and auction.BuyDialog
        and auction.BuyDialog:IsShown()

end

-- ================================================================
-- CLEAR RECIPE QUEUE
-- ================================================================

local function ClearQueue()

    if Busy() then

        Print(
            "Finish the current purchase or combat first."
        )

        return

    end

    local initial = #S.GetRecipeQueue()

    local removed = 0

    for i = 1, initial do

        if Busy() then
            break
        end

        local before = #S.GetRecipeQueue()

        if before == 0 then
            break
        end

        -- Use the existing queue removal system.
        -- Preserve shopping and order history databases.

        S.Clear(true)

        local after = #S.GetRecipeQueue()

        if after >= before then
            break
        end

        removed = removed + before - after

    end

    AH.Refresh()

    if #S.GetRecipeQueue() == 0 then

        Print("Recipe queue cleared.")

    else

        Print(
            tostring(removed) ..
            " recipes removed. Some recipes remain."
        )

    end

end

StaticPopupDialogs["NEWCRAFT_CLEAR_QUEUE_102"] = {

    text =
        "Remove all recipes from your shopping queue?",

    button1 = "Clear Queue",

    button2 = "Cancel",

    OnAccept = function()
        ClearQueue()
    end,

    timeout = 0,

    whileDead = true,

    hideOnEscape = true,

}

-- ================================================================
-- AUCTION HOUSE SHOPPING PROGRESS
-- ================================================================

local function CalculateProgress(recipe)

    local required = 0
    local purchased = 0
    local unknown = false

    for _, material in ipairs(
        recipe.materials or {}
    ) do

        local quantity =
            tonumber(material.required) or 0

        if quantity > 0
            and material.itemID
            and not material.manual then

            local searchable, reason =
                S.CanSearch(material)

            if searchable then

                local missing =
                    S.GetMissingToBuy(material)

                if type(missing) == "number" then

                    required =
                        required + quantity

                    purchased =
                        purchased +
                        math.max(
                            0,
                            quantity -
                            math.min(quantity, missing)
                        )

                else

                    unknown = true

                end

            elseif reason == "Loading..."
                or reason == "Unknown item" then

                unknown = true

            end

        end

    end

    if unknown then
        return nil, "Loading material data..."
    end

    if required == 0 then
        return nil, "No auction materials required"
    end

    local percent = math.floor(
        purchased / required * 100
    )

    percent = math.max(
        0,
        math.min(100, percent)
    )

    return percent

end

-- ================================================================
-- UI
-- ================================================================

local function Build(panel)

    if panel.NC102Extra then
        return panel.NC102Extra
    end

    local extra = CreateFrame(
        "Frame",
        nil,
        panel
    )

    extra:SetPoint(
        "BOTTOMLEFT",
        panel,
        "BOTTOMLEFT",
        14,
        34
    )

    extra:SetPoint(
        "BOTTOMRIGHT",
        panel,
        "BOTTOMRIGHT",
        -14,
        34
    )

    extra:SetHeight(56)

    extra.Label = extra:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )

    extra.Label:SetPoint(
        "TOPLEFT",
        0,
        0
    )

    extra.Label:SetTextColor(
        0.94, 0.77, 0.06
    )

    extra.Value = extra:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )

    extra.Value:SetPoint(
        "TOPRIGHT",
        0,
        0
    )

    extra.Bar = CreateFrame(
        "StatusBar",
        nil,
        extra
    )

    extra.Bar:SetPoint(
        "TOPLEFT",
        0,
        -15
    )

    extra.Bar:SetPoint(
        "TOPRIGHT",
        0,
        -15
    )

    extra.Bar:SetHeight(7)

    extra.Bar:SetStatusBarTexture(WHITE)

    extra.Bar:SetMinMaxValues(0, 100)

    extra.Bar.Background =
        extra.Bar:CreateTexture(
            nil,
            "BACKGROUND"
        )

    extra.Bar.Background:SetAllPoints()

    extra.Bar.Background:SetColorTexture(
        0.16, 0.16, 0.18, 1
    )

    local button = CreateFrame(
        "Button",
        nil,
        extra,
        "BackdropTemplate"
    )

    button:SetPoint(
        "BOTTOMLEFT",
        0,
        0
    )

    button:SetPoint(
        "BOTTOMRIGHT",
        0,
        0
    )

    button:SetHeight(26)

    button:SetBackdrop({

        bgFile = WHITE,
        edgeFile = WHITE,
        edgeSize = 1

    })

    button:SetBackdropColor(
        0.08, 0.08, 0.09, 1
    )

    button:SetBackdropBorderColor(
        0.94, 0.77, 0.06, 1
    )

    button.Text =
        button:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontNormalSmall"
        )

    button.Text:SetPoint("CENTER")

    button.Text:SetText(
        "Clear Recipe Queue"
    )

    button:SetScript("OnClick", function()

        if Busy() then
            return
        end

        StaticPopup_Show(
            "NEWCRAFT_CLEAR_QUEUE_102"
        )

    end)

    button:SetScript(
        "OnDisable",
        function(self)
            self:SetAlpha(0.45)
        end
    )

    button:SetScript(
        "OnEnable",
        function(self)
            self:SetAlpha(1)
        end
    )

    extra.Clear = button

    panel.NC102Extra = extra

    return extra

end

-- ================================================================
-- REFRESH
-- ================================================================

local function RestoreHeight(panel)

    if not panel
        or not panel.NC102Height then

        return

    end

    local old = panel.NC102Height

    if math.abs(
        panel:GetHeight() - old.final
    ) < 0.1 then

        panel:SetHeight(old.base)

    end

    panel.NC102Height = nil

end

local function Update()

    local panel =
        _G.NewCraftShoppingPanel

    if not panel then
        return
    end

    local recipe =
        S.GetShoppingViewRecipe()

    if not panel:IsVisible()
        or not recipe then

        if panel.NC102Extra then
            panel.NC102Extra:Hide()
        end

        return

    end

    local extra = Build(panel)

    local percent, message =
        CalculateProgress(recipe)

    if percent then

        extra.Label:SetText(
            "Shopping Progress"
        )

        extra.Value:SetText(
            tostring(percent) .. "%"
        )

        extra.Bar:SetValue(percent)

        extra.Bar:SetStatusBarColor(
            0.94, 0.77, 0.06, 1
        )

        extra.Bar:Show()

    else

        extra.Label:SetText(
            message or "Shopping progress"
        )

        extra.Value:SetText("")
        extra.Bar:Hide()

    end

    local count =
        #S.GetRecipeQueue()

    local showClear = count > 1

    extra.Clear:SetShown(showClear)

    extra.Clear:SetEnabled(
        not Busy()
    )

    local height =
        showClear and 56 or 26

    extra:SetHeight(height)

    local base = panel:GetHeight()

    local final =
        base + height + 16

    panel.NC102Height = {
        base = base,
        final = final
    }

    panel:SetHeight(final)

    extra:Show()

end

local originalRefresh = AH.Refresh

AH.Refresh = function(...)

    RestoreHeight(
        _G.NewCraftShoppingPanel
    )

    originalRefresh(...)

    if S.WithInventorySnapshot then

        S.WithInventorySnapshot(Update)

    else

        Update()

    end

end

local events = CreateFrame("Frame")

events:RegisterEvent(
    "PLAYER_REGEN_DISABLED"
)

events:RegisterEvent(
    "PLAYER_REGEN_ENABLED"
)

events:RegisterEvent(
    "GET_ITEM_INFO_RECEIVED"
)

events:SetScript("OnEvent", function()

    local panel =
        _G.NewCraftShoppingPanel

    if panel and panel:IsVisible() then

        AH.Refresh()

    end

end)