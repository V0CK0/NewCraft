
local ADDON_NAME, NC = ...
local S, AH = NC.Shopping, NC.AuctionHouse
if not S or not AH then return end

-- ================================================================
-- NEWCRAFT+
-- SHOPPING INTELLIGENCE - PHASE 1
-- ================================================================

local GOLD = "|cFFF1C40F"
local GREEN = "|cFF55DD88"
local BLUE = "|cFF60A5FA"
local RED = "|cFFFF6868"
local GRAY = "|cFF999999"
local R = "|r"

local WHITE = "Interface\\Buttons\\WHITE8X8"

local HISTORY_AGE = 14 * 86400
local MAX_SAMPLES = 12
local WARNING_FACTOR = 1.5

local warning

local function Num(n)
    if issecretvalue and issecretvalue(n) then
        return nil
    end

    if type(n) == "number"
        and n >= 0
        and n < math.huge then

        return n
    end
end

local function Print(text)
    print(GOLD .. "[NewCraft+] " .. R .. text)
end

-- ================================================================
-- SAVED VARIABLES
-- ================================================================

local function Store()
    if type(NewCraftOrderPlusDB) ~= "table" then
        NewCraftOrderPlusDB = {}
    end

    local db = NewCraftOrderPlusDB.shoppingIntelligence

    if type(db) ~= "table" then
        db = {}
        NewCraftOrderPlusDB.shoppingIntelligence = db
    end

    db.characters = db.characters or {}

    return db
end

local function Character()
    local key = UnitGUID("player")

    if not key then
        return nil
    end

    local db = Store()
    local c = db.characters[key]

    if type(c) ~= "table" then
        c = {
            pending = {},
            prices = {}
        }

        db.characters[key] = c
    end

    c.pending = c.pending or {}
    c.prices = c.prices or {}

    return c
end

local function BagCount(id)
    return Num(S.GetOwned({
        itemID = id
    }))
end

-- ================================================================
-- PURCHASE MEMORY
-- ================================================================

local function Reconcile(c, id)
    local p = c.pending[id]

    if not p then
        return 0
    end

    local count = BagCount(id)
    local quantity = Num(p.quantity) or 0

    if count ~= nil then

        if Num(p.lastOwned) ~= nil
            and count > p.lastOwned then

            quantity = math.max(
                0,
                quantity - (count - p.lastOwned)
            )
        end

        p.lastOwned = count
    end

    if quantity <= 0 then
        c.pending[id] = nil
        return 0
    end

    p.quantity = quantity

    return quantity
end

function S.GetPending(material)
    if not material
        or material.manual
        or not material.itemID then

        return 0
    end

    local c = Character()

    if not c then
        return 0
    end

    return Reconcile(c, material.itemID)
end

function S.GetMissingToBuy(material)
    local physical = S.GetMissing(material)

    if physical == nil then
        return nil
    end

    return math.max(
        0,
        physical - S.GetPending(material)
    )
end

-- ================================================================
-- PRICE HISTORY
-- ================================================================

local function RecentPrices(c, id)
    local now = GetServerTime()
    local result = {}

    for _, sample in ipairs(c.prices[id] or {}) do

        if Num(sample.unit)
            and sample.unit > 0
            and Num(sample.at)
            and sample.at <= now
            and now - sample.at <= HISTORY_AGE then

            result[#result + 1] = sample
        end
    end

    c.prices[id] =
        #result > 0 and result or nil

    return result
end

local function Reference(c, id)
    local samples = RecentPrices(c, id)

    if #samples < 3 then
        return nil
    end

    local units = {}

    for _, sample in ipairs(samples) do
        units[#units + 1] = sample.unit
    end

    table.sort(units)

    local n = #units

    if n % 2 == 1 then
        return units[(n + 1) / 2]
    end

    return (
        units[n / 2] + units[n / 2 + 1]
    ) / 2
end

-- ================================================================
-- CONFIRMED PURCHASE
-- ================================================================

function S.RecordConfirmedPurchase(
    material,
    quantity,
    quote
)
    if not material
        or material.manual
        or not material.itemID then

        return
    end

    quantity = Num(quantity)

    if not quantity or quantity <= 0 then
        return
    end

    local c = Character()

    if not c then
        return
    end

    local id = material.itemID
    local previous = Reconcile(c, id)

    c.pending[id] = {
        quantity = previous + quantity,
        lastOwned = BagCount(id),
        at = GetServerTime()
    }

    quote = Num(quote)

    if quote and quote > 0 then

        local samples = RecentPrices(c, id)

        samples[#samples + 1] = {
            unit = quote / quantity,
            at = GetServerTime()
        }

        while #samples > MAX_SAMPLES do
            table.remove(samples, 1)
        end

        c.prices[id] = samples
    end
end

-- ================================================================
-- SMART SHOPPING PROTECTION
-- ================================================================

function S.HideShoppingPriceWarning()
    if warning then
        warning:Hide()
    end
end

function S.CheckShoppingPrice(
    itemID,
    quantity,
    quote
)
    S.HideShoppingPriceWarning()

    local c = Character()

    quantity = Num(quantity)
    quote = Num(quote)

    if not c
        or Store().protection == false
        or not quantity
        or quantity <= 0
        or not quote
        or quote <= 0 then

        return
    end

    local reference = Reference(c, itemID)
    local unit = quote / quantity

    if not reference
        or unit < reference * WARNING_FACTOR then

        return
    end

    local auction = _G.AuctionHouseFrame
    local dialog = auction and auction.BuyDialog

    if not dialog
        or not dialog:IsShown()
        or dialog.itemID ~= itemID then

        return
    end

    if not warning then

        warning = CreateFrame(
            "Frame",
            nil,
            dialog,
            "BackdropTemplate"
        )

        warning:SetSize(320, 78)

        warning:SetPoint(
            "BOTTOM",
            dialog,
            "TOP",
            0,
            7
        )

        warning:SetBackdrop({
            bgFile = WHITE,
            edgeFile = WHITE,
            edgeSize = 1
        })

        warning:SetBackdropColor(
            0.07, 0.05, 0.04, 0.98
        )

        warning:SetBackdropBorderColor(
            0.95, 0.65, 0.16, 1
        )

        warning.text = warning:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlightSmall"
        )

        warning.text:SetPoint(
            "TOPLEFT", 8, -8
        )

        warning.text:SetPoint(
            "BOTTOMRIGHT", -8, 8
        )

        warning.text:SetJustifyH("CENTER")

        warning:Hide()

        dialog:HookScript(
            "OnHide",
            S.HideShoppingPriceWarning
        )
    end

    local increase = math.floor(
        (unit / reference - 1) * 100 + 0.5
    )

    warning.text:SetText(
        GOLD
        .. "PRICE WARNING  +"
        .. increase
        .. "%"
        .. R
        .. "\n"
        .. "Your recent median: "
        .. S.FormatMoney(reference)
        .. " / item\n"
        .. "Current quote: "
        .. S.FormatMoney(unit)
        .. " / item\n"
        .. GRAY
        .. "Cancel to skip or Buy Now to continue."
        .. R
    )

    warning:Show()
end

-- ================================================================
-- SMART SHOPPING - VARIANT B
-- ================================================================

local function Texture(parent, layer, red, green, blue)
    local t = parent:CreateTexture(nil, layer)

    t:SetColorTexture(
        red, green, blue, 1
    )

    return t
end

local function MakeBar(row)
    if row.NCIBar then
        return row.NCIBar
    end

    local bar = CreateFrame(
        "Frame", nil, row
    )

    bar:SetHeight(7)

    bar.bg = Texture(
        bar, "BACKGROUND",
        0.18, 0.18, 0.19
    )

    bar.bg:SetAllPoints()

    bar.owned = Texture(
        bar, "ARTWORK",
        0.33, 0.87, 0.53
    )

    bar.pending = Texture(
        bar, "ARTWORK",
        0.38, 0.65, 0.98
    )

    row.NCIBar = bar

    row:HookScript("OnEnter", function(self)

        local m = self.Material

        if not m then
            return
        end

        local owned = S.GetOwned(m)
        local missing = S.GetMissingToBuy(m)

        if m.quality then
            GameTooltip:AddLine(
                "Required quality: "
                .. tostring(m.quality),
                1, 0.82, 0.25
            )
        end

        if Num(owned) and Num(m.required) then

            GameTooltip:AddLine(
                "In bags: " .. owned,
                0.33, 0.87, 0.53
            )

            GameTooltip:AddLine(
                "Awaiting mail (estimated): "
                .. S.GetPending(m),
                0.38, 0.65, 0.98
            )

            if missing ~= nil then
                GameTooltip:AddLine(
                    "Still needed: " .. missing,
                    1, 1, 1
                )
            end

            if missing
                and missing > 0
                and S.CanSearch(m) then

                GameTooltip:AddLine(
                    "Click to search this material.",
                    1, 0.82, 0.25
                )
            end

            GameTooltip:Show()
        end
    end)

    row:HookScript(
        "OnMouseUp",
        function(self, button)

            local m = self.Material

            if button == "LeftButton"
                and m
                and (S.GetMissingToBuy(m) or 0) > 0
                and S.CanSearch(m) then

                local click = self.Search:GetScript(
                    "OnClick"
                )

                if click then
                    click(self.Search)
                end
            end
        end
    )

    return bar
end

local function Segment(
    texture,
    bar,
    start,
    fraction
)
    texture:ClearAllPoints()

    if fraction <= 0 then
        texture:Hide()
        return
    end

    texture:SetPoint(
        "TOPLEFT",
        bar,
        "TOPLEFT",
        bar:GetWidth() * start,
        0
    )

    texture:SetSize(
        bar:GetWidth() * fraction,
        7
    )

    texture:Show()
end

-- ================================================================
-- MATERIAL ROW
-- ================================================================

local function StyleRow(row)
    local m = row.Material

    if not m then
        return
    end

    local bar = MakeBar(row)
    local width = row:GetWidth()

    local owned = Num(S.GetOwned(m))
    local required = Num(m.required)
    local missing = S.GetMissingToBuy(m)
    local pending = S.GetPending(m)

    local status = "Manual"
    local color = GRAY
    local count = ""

    if owned and required and required > 0 then

        local have = math.min(
            required,
            owned
        )

        local waiting = math.min(
            required - have,
            pending
        )

        count =
            (have + waiting)
            .. "/"
            .. required

        if have >= required then

            status = "Complete"
            color = GREEN

        elseif missing == 0 then

            status = "Awaiting mail"
            color = BLUE

        elseif S.CanSearch(m) then

            status = "Buy " .. missing
            color = RED

        else

            status = "Missing " .. missing
            color = RED
        end

        bar:SetSize(
            math.max(1, width - 104),
            7
        )

        Segment(
            bar.owned,
            bar,
            0,
            have / required
        )

        Segment(
            bar.pending,
            bar,
            have / required,
            waiting / required
        )

        bar:Show()

    else
        bar:Hide()
    end

    local name = S.GetMaterialDisplay(m)

    row.Name:SetText(name)

    row.Name:ClearAllPoints()
    row.Name:SetPoint("TOPLEFT", 42, -5)

    row.Name:SetWidth(
        math.max(1, width - 145)
    )

    row.Quantity:ClearAllPoints()
    row.Quantity:SetPoint("TOPRIGHT", -7, -5)
    row.Quantity:SetWidth(98)
    row.Quantity:SetJustifyH("RIGHT")

    row.Quantity:SetText(
        color .. status .. R
    )

    row.Price:ClearAllPoints()
    row.Price:SetPoint("TOPRIGHT", -7, -20)
    row.Price:SetWidth(54)
    row.Price:SetJustifyH("RIGHT")

    row.Price:SetText(
        color .. count .. R
    )

    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", 42, -23)

    row.Icon:SetSize(28, 28)
    row.Icon:ClearAllPoints()
    row.Icon:SetPoint("LEFT", 7, 0)

    row.Search:Hide()

    if row.NewCraftQualityIcon then
        row.NewCraftQualityIcon:Hide()
    end

    if row.NewCraftQualityLabel then
        row.NewCraftQualityLabel:Hide()
    end

    row:SetHeight(36)
end

-- ================================================================
-- SHOPPING PANEL
-- ================================================================

local function Position(
    object,
    panel,
    x,
    y,
    point
)
    object:ClearAllPoints()

    object:SetPoint(
        point or "TOPLEFT",
        panel,
        point or "TOPLEFT",
        x,
        -y
    )
end

local function StylePanel()
    local panel = _G.NewCraftShoppingPanel
    local recipe = (S.GetShoppingViewRecipe or S.GetTrackedRecipe)()

    if not panel
        or not panel:IsVisible()
        or not recipe then

        return
    end

    panel.ProgressText:Hide()
    panel.ProgressBar:Hide()

    local visible = {}

    for _, row in ipairs({
        panel:GetChildren()
    }) do

        if row.Material
            and row.Name
            and row.Quantity
            and row.Price
            and row.Search
            and row:IsShown() then

            visible[#visible + 1] = row
        end
    end

    table.sort(visible, function(a, b)
        return
            (a.NCIIndex or 0)
            < (b.NCIIndex or 0)
    end)

    local y = 64

    for _, row in ipairs(visible) do
        StyleRow(row)
        Position(row, panel, 14, y)

        y = y + 41
    end

    if panel.Previous:IsShown() then

        Position(
            panel.Previous,
            panel,
            14,
            y
        )

        Position(
            panel.Next,
            panel,
            -14,
            y,
            "TOPRIGHT"
        )

        panel.PageText:ClearAllPoints()

        panel.PageText:SetPoint(
            "TOP",
            panel,
            "TOP",
            0,
            -y - 5
        )

        y = y + 30
    end

    Position(panel.Summary, panel, 14, y)

    y = y + panel.Summary:GetHeight() + 8

    Position(panel.EstimateNote, panel, 14, y)

    y = y + 19

    panel.CompleteText:Hide()

    local buy = false
    local mail = false
    local other = false

    for _, m in ipairs(recipe.materials or {}) do

        local physical = S.GetMissing(m)
        local missing = S.GetMissingToBuy(m)

        if missing
            and missing > 0
            and S.CanSearch(m) then

            buy = true
        end

        if physical
            and physical > 0
            and S.GetPending(m) > 0 then

            mail = true
        end

        if physical ~= 0
            and (missing == nil or missing > 0)
            and not S.CanSearch(m) then

            other = true
        end
    end

    local button = panel.SearchAll

    local label
    local rgb
    local enabled

    if buy then

        label = "Shop Missing Materials"
        rgb = {0.94, 0.77, 0.06}
        enabled = true

    elseif mail then

        label = "Collect Your Materials"
        rgb = {0.38, 0.65, 0.98}
        enabled = false

    elseif other then

        label = "Check Required Reagents"
        rgb = {0.45, 0.45, 0.45}
        enabled = false

    else

        label = "Shopping Complete"
        rgb = {0.33, 0.87, 0.53}
        enabled = false
    end

    Position(button, panel, 14, y)

    button.Text:SetText(label)

    button.Text:SetTextColor(
        0.08, 0.08, 0.08, 1
    )

    button:SetBackdropColor(
        rgb[1], rgb[2], rgb[3], 1
    )

    button:SetBackdropBorderColor(
        rgb[1], rgb[2], rgb[3], 1
    )

    button:SetEnabled(enabled)

    y = y + 40

    Position(panel.Clear, panel, 14, y)

    panel:SetHeight(y + 49)
end

local oldRefresh = AH.Refresh

AH.Refresh = function(...)
    oldRefresh(...)
    StylePanel()
end

-- ================================================================
-- INVENTORY EVENTS
-- ================================================================

local events = CreateFrame("Frame")

events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")

local function ReconcileAll()
    local c = Character()

    if c then
        for id in pairs(c.pending) do
            Reconcile(c, id)
        end
    end
end

events:SetScript("OnEvent", function(_, event)

    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(2, ReconcileAll)
    else
        ReconcileAll()
    end
end)

-- ================================================================
-- SHOPPING COMMANDS
-- ================================================================

local previous = SlashCmdList.NEWCRAFTSHOPPING

SlashCmdList.NEWCRAFTSHOPPING = function(message, ...)

    local command = (message or "")
        :lower()
        :match("^%s*(.-)%s*$")

    local id = command:match(
        "^pending clear (%d+)$"
    )

    if id then

        local c = Character()

        if c then
            c.pending[tonumber(id)] = nil
        end

        Print(
            "Pending balance cleared for item "
            .. id .. "."
        )

        AH.Refresh()

    elseif command == "pending" then

        local c = Character()
        local any = false

        if c then

            for itemID in pairs(c.pending) do

                local quantity = Reconcile(
                    c, itemID
                )

                if quantity > 0 then

                    any = true

                    local name = S.GetMaterialDisplay({
                        itemID = itemID
                    })

                    Print(
                        name
                        .. ": "
                        .. quantity
                        .. " awaiting mail (ID "
                        .. itemID
                        .. ")"
                    )
                end
            end
        end

        if not any then
            Print("No pending purchases.")
        end

        Print(
            "/ncshop pending clear <itemID> - reset an incorrect pending balance"
        )

    elseif command == "protection on"
        or command == "protection off" then

        Store().protection =
            command == "protection on"

        if not Store().protection then
            S.HideShoppingPriceWarning()
        end

        Print(
            "Price protection: "
            .. (
                Store().protection
                and "ON"
                or "OFF"
            )
        )

    elseif previous then
        previous(message, ...)
    end
end
