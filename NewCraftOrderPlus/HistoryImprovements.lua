local ADDON_NAME, NC = ...

local H = NC.OrderHistory

if not H then return end

-- ================================================================
-- NEWCRAFT+
-- SMART ORDER TRACKING & HISTORY IMPROVEMENTS
-- v0.9.1
-- ================================================================

local VERSION = NC.Config.Version

local GOLD, GREEN = "|cFFF1C40F", "|cFF55DD88"
local GRAY, ORANGE = "|cFF999999", "|cFFFFB74D"
local RED, PURPLE, END = "|cFFFF6666", "|cFFBB66FF", "|r"

local GOLDICON =
    "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:2:0|t"

local legacyOpen, legacyStatus = H.Open, H.Status

local panel, toast, refresh, ticker

local page, allChars = 1, false

local search = ""
local statusFilter = "All"
local typeFilter = "All"
local crafterFilter = "All"

-- NC102 DATE FILTER
local dateFilter = "All Time"

local dateOptions = {
    "All Time",
    "7 Days",
    "30 Days"
}

local datePeriods = {
    ["7 Days"] = 7 * 86400,
    ["30 Days"] = 30 * 86400
}

local function MatchesDate(record)

    local period = datePeriods[dateFilter]

    if not period then
        return true
    end

    local created = tonumber(record.created)

    if not created or created <= 0 then
        return false
    end

    local now = GetServerTime()

    return created >= now - period
        and created <= now

end

local statuses = {
    "All",
    "Submitted",
    "Pending",
    "In progress",
    "Completed",
    "Canceled",
    "Rejected",
    "Expired",
    "Unverified"
}

local types = {
    "All",
    "New Craft",
    "Recraft",
    "PvP Craft",
    "PvP Recraft"
}

local PER_PAGE = 4

-- ================================================================
-- HELPERS
-- ================================================================

local function Print(s)
    print(GOLD .. "[NewCraft+] " .. END .. s)
end

local function Now()
    return GetServerTime()
end

local function Num(v)
    return type(v) == "number"
        and v >= 0
        and v < math.huge
        and v or nil
end

-- ================================================================
-- SETTINGS
--
-- Existing orderHistory90 database remains unchanged.
-- ================================================================

local function DB()

    NewCraftOrderPlusDB = NewCraftOrderPlusDB or {}

    local db = NewCraftOrderPlusDB

    if type(db.history91) ~= "table" then
        db.history91 = {}
    end

    local s = db.history91

    if type(s.seen) ~= "table" then
        s.seen = {}
    end

    if s.alerts == nil then
        s.alerts = true
    end

    if s.sound == nil then
        s.sound = true
    end

    return s
end

local function RawRecords()

    local d =
        NewCraftOrderPlusDB
        and NewCraftOrderPlusDB.orderHistory90

    return d
        and type(d.records) == "table"
        and d.records
        or {}
end

-- ================================================================
-- MONEY FORMAT
-- ================================================================

local function Money(v)

    if not Num(v) then
        return "Unknown"
    end

    if v == 0 then
        return "0 " .. GOLDICON
    end

    return NC.Shopping.FormatMoney(
        math.floor(v + 0.5)
    )
end

-- ================================================================
-- DURATION FORMAT
-- ================================================================

local function Duration(v)

    if not Num(v) then
        return "Unknown"
    end

    v = math.floor(v)

    local days = math.floor(v / 86400)
    local hours = math.floor(v / 3600) % 24
    local mins = math.floor(v / 60) % 60

    if days > 0 then
        return days .. "d " .. hours .. "h " .. mins .. "m"
    end

    if hours > 0 then
        return hours .. "h " .. mins .. "m"
    end

    if mins > 0 then
        return mins .. "m " .. (v % 60) .. "s"
    end

    return v .. "s"
end

local function TimeTaken(r)

    local a = Num(r.created)
    local b = Num(r.completedSeen)

    if r.status == "Completed"
        and a and b and b >= a then

        return b - a
    end
end

-- ================================================================
-- ORDER STATUS
-- ================================================================

local function Status(r)

    local s = r.status or "Unverified"

    if (s == "Submitted"
        or s == "Pending"
        or s == "In progress")

        and Num(r.expectedEnd)
        and Now() >= r.expectedEnd then

        return "Unverified"
    end

    return s
end

local function StatusColor(s)

    if s == "Completed" then
        return GREEN
    end

    if s == "Canceled"
        or s == "Rejected"
        or s == "Expired" then

        return RED
    end

    if s == "Unverified" then
        return GRAY
    end

    return ORANGE
end

local function Saved(r)

    if r.status == "Completed"
        and Num(r.standard)
        and Num(r.commission) then

        return math.max(
            0,
            r.standard - r.commission
        )
    end
end

-- ================================================================
-- CHARACTER FILTER
-- ================================================================

local function CharacterRecords()

    local out = {}
    local guid = UnitGUID("player")

    for _, r in ipairs(RawRecords()) do

        if allChars
            or (guid and r.characterGUID == guid) then

            out[#out + 1] = r
        end
    end

    return out
end

-- ================================================================
-- EXTENDED STATISTICS
-- ================================================================

local function Stats(rows)

    local s = {
        completed = 0,
        savings = 0,
        commission = 0,
        active = 0,
        unknown = 0,
        missingPrice = 0,

        new = 0,
        recraft = 0,
        pvp = 0,

        time = 0,
        timed = 0,
        priced = 0,

        favorite = "None",
        favoriteCount = 0
    }

    local crafters = {}

    for _, r in ipairs(rows) do

        local state = Status(r)

        if state == "Completed" then

            s.completed = s.completed + 1

            if Num(r.commission) then
                s.commission = s.commission + r.commission
                s.priced = s.priced + 1
            end

            local saved = Saved(r)

            if saved ~= nil then
                s.savings = s.savings + saved
            else
                s.missingPrice = s.missingPrice + 1
            end

            -- Craft types.

            if r.kind == "New Craft" then

                s.new = s.new + 1

            elseif r.kind == "Recraft" then

                s.recraft = s.recraft + 1

            elseif r.kind == "PvP Craft"
                or r.kind == "PvP Recraft" then

                s.pvp = s.pvp + 1
            end

            -- Average time to verified completion.

            local dt = TimeTaken(r)

            if dt then
                s.time = s.time + dt
                s.timed = s.timed + 1
            end

            -- Favorite crafter.

            if type(r.crafter) == "string"
                and r.crafter ~= "" then

                crafters[r.crafter] =
                    (crafters[r.crafter] or 0) + 1
            end

        elseif state == "Pending"
            or state == "In progress" then

            s.active = s.active + 1

        elseif state == "Submitted"
            or state == "Unverified" then

            s.unknown = s.unknown + 1
        end
    end

    for name, n in pairs(crafters) do

        if n > s.favoriteCount
            or (
                n == s.favoriteCount
                and name < s.favorite
            ) then

            s.favorite = name
            s.favoriteCount = n
        end
    end

    return s
end

-- ================================================================
-- CRAFTER FILTER OPTIONS
-- ================================================================

local function Crafters(rows)

    local list, seen = {}, {}

    for _, r in ipairs(rows) do

        if type(r.crafter) == "string"
            and r.crafter ~= ""
            and not seen[r.crafter] then

            seen[r.crafter] = true

            list[#list + 1] = r.crafter
        end
    end

    table.sort(list)
    table.insert(list, 1, "All")

    return list
end

-- ================================================================
-- FILTER SELECTION
--
-- Left click: next option.
-- Right click: reset to All.
-- ================================================================

local function Cycle(list, current, mouse)

    if mouse == "RightButton" then
        return list[1]
    end

    for i, v in ipairs(list) do

        if v == current then
            return list[i % #list + 1]
        end
    end

    return list[1]
end

-- ================================================================
-- SEARCH AND ADVANCED FILTERS
-- ================================================================

local function Filter(rows)

    local result = {}

    local q = search
        :lower()
        :match("^%s*(.-)%s*$")

    for _, r in ipairs(rows) do

        local hay = table.concat({

            r.name or "",
            r.crafter or "",
            r.character or "",
            r.kind or "",
            tostring(r.level or "")

        }, " "):lower()

        if MatchesDate(r)
            and (statusFilter == "All"
                or Status(r) == statusFilter)

            and (typeFilter == "All"
                or r.kind == typeFilter)

            and (crafterFilter == "All"
                or r.crafter == crafterFilter)

            and (q == ""
                or hay:find(q, 1, true)) then

            result[#result + 1] = r
        end
    end

    return result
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

    f:SetBackdropColor(r, g, b, 0.98)
    f:SetBackdropBorderColor(er, eg, eb, 1)
end

local function Label(parent, font, x, y, w, text)

    local t = parent:CreateFontString(
        nil,
        "OVERLAY",
        font or "GameFontHighlightSmall"
    )

    t:SetPoint("TOPLEFT", x, y)
    t:SetJustifyH("LEFT")

    if w then
        t:SetWidth(w)
        t:SetWordWrap(false)
    end

    t:SetText(text or "")

    return t
end

-- ================================================================
-- ENABLED / DISABLED BUTTON DESIGN
-- ================================================================

local function Paint(b, enabled)

    if enabled then

        Backdrop(
            b,
            0.16, 0.13, 0.055,
            0.945, 0.769, 0.059
        )

        b.text:SetTextColor(
            1, 0.84, 0.18
        )

    else

        Backdrop(
            b,
            0.12, 0.12, 0.14,
            0.30, 0.30, 0.32
        )

        b.text:SetTextColor(
            0.50, 0.50, 0.52
        )
    end

    b:SetEnabled(enabled)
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

    b.text = b:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )

    b.text:SetPoint("CENTER")
    b.text:SetWidth(w - 8)
    b.text:SetWordWrap(false)
    b.text:SetText(text)

    b:RegisterForClicks(
        "LeftButtonUp",
        "RightButtonUp"
    )

    b:SetScript("OnClick", click)

    Paint(b, true)

    return b
end

-- ================================================================
-- WHITE CLOSE BUTTON
-- ================================================================

local function CloseButton(parent, x, y, click)

    local b = CreateFrame(
        "Button",
        nil,
        parent
    )

    b:SetSize(24, 24)
    b:SetPoint("TOPLEFT", x, y)

    local t = b:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalLarge"
    )

    t:SetPoint("CENTER")
    t:SetText("X")
    t:SetTextColor(1, 1, 1)

    b:SetScript("OnClick", click)

    return b
end

-- ================================================================
-- REAL ITEM LINKS
-- ================================================================

local function ItemToken(r)

    if type(r.itemLink) == "string" then

        return r.itemLink:match(
            "|H(item:[^|]+)|h"
        )
    end
end

local function ItemClick(r)

    local token = r and ItemToken(r)

    if token
        and type(SetItemRef) == "function" then

        SetItemRef(
            token,
            r.itemLink,
            "LeftButton"
        )

    else

        Print(
            "Item link is not available for this order."
        )
    end
end

-- ================================================================
-- ORDER DETAILS TOOLTIP
-- ================================================================

-- ================================================================
-- NEWCRAFT+ HISTORY VISUAL POLISH
-- ================================================================

local function HistorySafe(fn, ...)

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

local function HistoryItemID(r)

    local id = tonumber(r.itemID)

    if id and id > 0 then
        return id
    end

    local entry = HistorySafe(
        NC.GetCatalogEntry,
        r.recipeID
    )

    if type(entry) == "table" then

        id = tonumber(
            entry.itemID or entry.outputItemID
        )

        if id and id > 0 then
            return id
        end

    end

    local T = C_TradeSkillUI

    local data = HistorySafe(
        T and T.GetRecipeSchematic,
        r.recipeID,
        false
    )

    if type(data) == "table" then

        id = tonumber(data.outputItemID)

        if id and id > 0 then
            return id
        end

    end

end

local function HistoryKindColor(kind)

    if kind == "New Craft" then
        return GREEN
    end

    if kind == "Recraft" then
        return "|cFF69CCF0"
    end

    if kind == "PvP Craft"
        or kind == "PvP Recraft" then

        return ORANGE

    end

    return GRAY

end

local function RowTooltip(row)

    local r = row.record

    if not r then
        return
    end

    GameTooltip:SetOwner(
        row,
        "ANCHOR_RIGHT"
    )

    GameTooltip:SetText(
        r.name or "Order",
        1, .82, 0, 1, false
    )

    GameTooltip:AddLine(
        "Customer: |cFF69CCF0" ..
        (r.character or "Unknown") ..
        END,
        1, 1, 1, false
    )

    GameTooltip:AddLine(
        "Crafter: " ..
        GOLD ..
        (r.crafter or "Unknown") ..
        END,
        1, 1, 1, false
    )

    GameTooltip:AddLine(
        "Standard: " .. Money(r.standard),
        1, 1, 1, false
    )

    GameTooltip:AddLine(
        "Commission: " .. Money(r.commission),
        1, 1, 1, false
    )

    GameTooltip:AddLine(
        "Order ID: " ..
        tostring(r.orderID or "Not matched"),
        1, 1, 1, false
    )

    GameTooltip:AddLine(
        "Time to verified completion: " ..
        Duration(TimeTaken(r)),
        1, 1, 1, false
    )

    if Num(r.lastSeen) then

        GameTooltip:AddLine(
            "Last verified: " ..
            date(
                "%d.%m.%Y %H:%M",
                r.lastSeen
            ),
            1, 1, 1, false
        )

    end

    GameTooltip:Show()

end


-- ================================================================
-- RESET FILTERS
-- ================================================================

local function ResetFilters()

    statusFilter = "All"
    typeFilter = "All"
    crafterFilter = "All"
    dateFilter = "All Time"

    search = ""
    page = 1

    if panel then

        panel.search:SetText("")
        panel.search:ClearFocus()
    end
end

-- ================================================================
-- BUILD NEW ORDER HISTORY PANEL
-- ================================================================

-- ================================================================
-- NC102_HISTORY_RESET
-- ================================================================

local RESET_POPUP =
    "NEWCRAFT_RESET_ORDER_HISTORY_102"

StaticPopupDialogs[RESET_POPUP] = {

    text =
        "Reset order history for %s?\n\n" ..
        "Completed, canceled, rejected and expired " ..
        "orders will be permanently deleted.\n\n" ..
        "Active and unverified orders will be kept.\n\n" ..
        "|cFFFF6666This action cannot be undone.|r",

    button1 = "Reset History",

    button2 = "Cancel",

    timeout = 0,

    whileDead = true,

    hideOnEscape = true,

    preferredIndex = 3,

    OnAccept = function(_, scope)

        if type(scope) ~= "table" then
            return
        end

        if not scope.allCharacters
            and UnitGUID("player") ~= scope.guid then

            Print(
                "Character changed. History was not reset."
            )

            return

        end

        if not H.ResetTerminalHistory then
            return
        end

        local removed =
            H.ResetTerminalHistory(
                scope.guid,
                scope.allCharacters
            )

        ResetFilters()

        if refresh then
            refresh()
        end

        if removed > 0 then

            Print(
                GREEN ..
                "Order history reset." ..
                END ..
                " " ..
                tostring(removed) ..
                " orders removed."
            )

        else

            Print("No orders to reset.")

        end

    end,

}

local function ShowHistoryReset()

    local guid = UnitGUID("player")

    if not allChars and not guid then
        return
    end

    if not H.CountResettableHistory then
        return
    end

    local count =
        H.CountResettableHistory(
            guid,
            allChars
        )

    if count == 0 then

        Print(
            "No completed or closed orders to reset."
        )

        return

    end

    local scope = {

        guid = guid,

        allCharacters = allChars == true,

    }

    local scopeName =
        scope.allCharacters
        and "all characters"
        or "your current character"

    StaticPopup_Show(
        RESET_POPUP,
        scopeName,
        nil,
        scope
    )

end

local function Build()

    if panel then
        return
    end

    panel = CreateFrame(
        "Frame",
        "NewCraftOrderHistory91Panel",
        UIParent,
        "BackdropTemplate"
    )

    panel:SetSize(600, 728)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")

    Backdrop(
        panel,
        0.035, 0.035, 0.05,
        0.945, 0.769, 0.059
    )

    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")

    panel:SetScript(
        "OnDragStart",
        panel.StartMoving
    )

    panel:SetScript(
        "OnDragStop",
        panel.StopMovingOrSizing
    )

    -- Fit the panel on smaller screens.

    panel:SetScale(
        math.min(
            1,
            (UIParent:GetHeight() - 36) / 728,
            (UIParent:GetWidth() - 36) / 600
        )
    )

    -- ============================================================
    -- HEADER
    -- ============================================================

    Label(
        panel,
        "GameFontNormalLarge",
        14, -12, 540,
        GOLD .. "NewCraft Order History" .. END
    )

    Label(
        panel,
        nil,
        14, -35, 540,
        GRAY .. "Your personal crafting statistics" .. END
    )

    CloseButton(
        panel,
        564, -8,
        function()
            panel:Hide()
        end
    )

    -- ============================================================
    -- CHARACTER SELECTION
    -- ============================================================

    panel.character = Button(

        panel,
        14, -57, 170, 24,

        "Current Character",

        function()

            allChars = not allChars

            ResetFilters()
            refresh()
        end
    )

    Button(

        panel,
        416, -57, 170, 24,

        "Refresh History",

        function()

            refresh()

            Print(
                "To verify live status, open Crafting Orders > My Orders and refresh there."
            )
        end
    )

    -- ============================================================
    -- MAIN STATISTICS
    -- ============================================================

    panel.tiles = {}

    for i, title in ipairs({

        "COMPLETED CRAFTS",
        "TOTAL SAVINGS",
        "ACTIVE (LAST SEEN)",
        "COMPLETED COMMISSION"

    }) do

        local f = CreateFrame(
            "Frame",
            nil,
            panel,
            "BackdropTemplate"
        )

        f:SetSize(280, 53)

        f:SetPoint(
            "TOPLEFT",
            14 + ((i - 1) % 2) * 292,
            -91 - math.floor((i - 1) / 2) * 60
        )

        Backdrop(
            f,
            0.09, 0.09, 0.11,
            0.22, 0.22, 0.24
        )

        Label(
            f,
            nil,
            9, -7, 262,
            GRAY .. title .. END
        )

        panel.tiles[i] = Label(
            f,
            "GameFontNormalLarge",
            9, -25, 262,
            ""
        )
    end

    -- ============================================================
    -- EXTENDED STATISTICS
    -- ============================================================

    local ext = CreateFrame(
        "Frame",
        nil,
        panel,
        "BackdropTemplate"
    )

    ext:SetSize(572, 84)
    ext:SetPoint("TOPLEFT", 14, -211)

    Backdrop(
        ext,
        0.09, 0.09, 0.11,
        0.22, 0.22, 0.24
    )

    panel.breakdown = Label(
        ext, nil, 9, -8, 554, ""
    )

    panel.average = Label(
        ext, nil, 9, -26, 554, ""
    )

    panel.time = Label(
        ext, nil, 9, -44, 554, ""
    )

    panel.favorite = Label(
        ext, nil, 9, -62, 554, ""
    )

    panel.note = Label(
        panel, nil, 14, -303, 572, ""
    )

    -- ============================================================
    -- ORDER HISTORY HEADER
    -- ============================================================

    Label(
        panel,
        "GameFontNormal",
        14, -324, 560,
        GOLD .. "ORDER HISTORY" .. END
    )

    -- ============================================================
    -- SEARCH BOX
    -- ============================================================

    panel.search = CreateFrame(
        "EditBox",
        nil,
        panel,
        "InputBoxTemplate"
    )

    panel.search:SetSize(338, 23)
    panel.search:SetPoint("TOPLEFT", 20, -344)
    panel.search:SetAutoFocus(false)
    panel.search:SetMaxLetters(100)

    panel.search:SetScript(
        "OnTextChanged",
        function(self)

            search = self:GetText() or ""

            page = 1

            refresh()
        end
    )

    panel.search:SetScript(
        "OnEscapePressed",
        function(self)
            self:ClearFocus()
        end
    )

    panel.search:SetScript(
        "OnEnterPressed",
        function(self)
            self:ClearFocus()
        end
    )

    Button(
        panel,
        478, -344, 108, 23,
        "Clear Filters",
        function()

            ResetFilters()
            refresh()
        end
    )

    -- ============================================================
    -- STATUS FILTER
    -- ============================================================

    panel.date = Button(
        panel,
        368, -344, 100, 23,
        "All Time",

        function(_, mouse)

            dateFilter = Cycle(
                dateOptions,
                dateFilter,
                mouse
            )

            page = 1

            refresh()

        end
    )

    panel.date:HookScript("OnEnter", function(self)

        GameTooltip:SetOwner(self, "ANCHOR_TOP")

        GameTooltip:SetText("Order Date")

        GameTooltip:AddLine(
            "Filter by order creation date.",
            1, 1, 1
        )

        GameTooltip:AddLine(
            "Left-click: change period",
            0.7, 0.7, 0.7
        )

        GameTooltip:AddLine(
            "Right-click: reset",
            0.7, 0.7, 0.7
        )

        GameTooltip:Show()

    end)

    panel.date:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    panel.status = Button(
        panel,
        14, -374, 180, 24,
        "Status: All",

        function(_, mouse)

            statusFilter = Cycle(
                statuses,
                statusFilter,
                mouse
            )

            page = 1

            refresh()
        end
    )

    -- ============================================================
    -- CRAFT TYPE FILTER
    -- ============================================================

    panel.kind = Button(
        panel,
        204, -374, 172, 24,
        "Type: All",

        function(_, mouse)

            typeFilter = Cycle(
                types,
                typeFilter,
                mouse
            )

            page = 1

            refresh()
        end
    )

    -- ============================================================
    -- CRAFTER FILTER
    -- ============================================================

    panel.crafter = Button(
        panel,
        386, -374, 200, 24,
        "Crafter: All",

        function(_, mouse)

            crafterFilter = Cycle(
                Crafters(CharacterRecords()),
                crafterFilter,
                mouse
            )

            page = 1

            refresh()
        end
    )

    Label(
        panel,
        nil,
        14, -405, 572,

        GRAY ..
        "Search item / crafter / customer. Click filters to cycle; right-click to reset." ..
        END
    )

    -- ============================================================
    -- ORDER ROWS
    -- ============================================================

    panel.rows = {}

    for i = 1, PER_PAGE do

        local row = CreateFrame(
            "Frame",
            nil,
            panel,
            "BackdropTemplate"
        )

        row:SetSize(572, 50)

        row:SetPoint(
            "TOPLEFT",
            14,
            -422 - (i - 1) * 53
        )

        Backdrop(
            row,
            0.09, 0.09, 0.11,
            0.18, 0.18, 0.20
        )

        -- NC_HISTORY_STATUS_STRIP

        row.statusStrip = row:CreateTexture(
            nil,
            "ARTWORK"
        )

        row.statusStrip:SetPoint(
            "TOPLEFT",
            row,
            "TOPLEFT",
            1, -2
        )

        row.statusStrip:SetPoint(
            "BOTTOMLEFT",
            row,
            "BOTTOMLEFT",
            1, 2
        )

        row.statusStrip:SetWidth(3)

        -- Clickable item icon.

        local b = CreateFrame(
            "Button",
            nil,
            row
        )

        b:SetSize(34, 34)
        b:SetPoint("LEFT", 8, 0)

        row.icon = b:CreateTexture(
            nil,
            "ARTWORK"
        )

        row.icon:SetAllPoints(b)

        b:SetScript(
            "OnClick",
            function()
                ItemClick(row.record)
            end
        )

        b:SetScript(
            "OnEnter",
            function(self)

                local r = row.record

                if r then

                    GameTooltip:SetOwner(
                        self,
                        "ANCHOR_RIGHT"
                    )

                    if ItemToken(r) then

                        if pcall(
                            GameTooltip.SetHyperlink,
                            GameTooltip,
                            r.itemLink
                        ) then

                            GameTooltip:Show()
                            return

                        end

                    else

                        local id = HistoryItemID(r)

                        if id and pcall(
                            GameTooltip.SetItemByID,
                            GameTooltip,
                            id
                        ) then

                            GameTooltip:Show()
                            return

                        end

                    end

                end

                RowTooltip(row)
            end
        )

        b:SetScript(
            "OnLeave",
            function()
                GameTooltip:Hide()
            end
        )

        -- Item information.

        row.name = Label(
            row,
            "GameFontNormal",
            49, -4, 370,
            ""
        )

        row.detail = Label(
            row,
            nil,
            49, -19, 370,
            ""
        )

        row.date = Label(
            row,
            nil,
            49, -34, 370,
            ""
        )

        -- Price, status and savings.

        row.money = Label(
            row,
            "GameFontNormal",
            423, -4, 140,
            ""
        )

        row.status = Label(
            row,
            nil,
            423, -19, 140,
            ""
        )

        row.save = Label(
            row,
            nil,
            423, -34, 140,
            ""
        )

        for _, t in ipairs({

            row.money,
            row.status,
            row.save

        }) do

            t:SetJustifyH("RIGHT")
        end

        row:EnableMouse(true)

        row:SetScript(
            "OnEnter",
            RowTooltip
        )

        row:SetScript(
            "OnLeave",
            function()
                GameTooltip:Hide()
            end
        )

        panel.rows[i] = row
    end

    -- ============================================================
    -- EMPTY HISTORY
    -- ============================================================

    panel.empty = Label(
        panel,
        "GameFontNormal",
        24, -443, 552,

        GRAY ..
        "No orders recorded yet." ..
        END
    )

    -- ============================================================
    -- PAGINATION
    -- ============================================================

    panel.prev = Button(
        panel,
        14, -638, 86, 24,
        "Previous",

        function()

            page = math.max(1, page - 1)

            refresh()
        end
    )

    panel.next = Button(
        panel,
        500, -638, 86, 24,
        "Next",

        function()

            page = page + 1

            refresh()
        end
    )

    panel.pages = Label(
        panel,
        nil,
        110, -645, 380,
        ""
    )

    panel.pages:SetJustifyH("CENTER")

    -- ============================================================
    -- CUSTOMER NOTIFICATION SETTINGS
    -- ============================================================

    panel.alerts = Button(
        panel,
        14, -668, 104, 20,
        "Alerts: ON",

        function()

            local s = DB()

            s.alerts = not s.alerts

            if not s.alerts and toast then
                toast:Hide()
            end

            refresh()
        end
    )

    panel.sound = Button(
        panel,
        128, -668, 104, 20,
        "Sound: ON",

        function()

            local s = DB()

            s.sound = not s.sound

            refresh()
        end
    )

    -- ============================================================
    -- FOOTER
    -- ============================================================

    -- RESET HISTORY BUTTON

    panel.resetHistory = Button(

        panel,

        416, -668, 170, 20,

        "Reset History",

        function(_, mouse)

            if mouse == "RightButton" then
                return
            end

            ShowHistoryReset()

        end

    )

    Backdrop(
        panel.resetHistory,
        0.16, 0.055, 0.055,
        0.72, 0.27, 0.27
    )

    panel.resetHistory.text:SetTextColor(
        1, 0.40, 0.40
    )

    panel.resetHistory:SetScript(

        "OnEnter",

        function(self)

            GameTooltip:SetOwner(
                self,
                "ANCHOR_TOP"
            )

            GameTooltip:SetText(
                "Reset History",
                1, 0.40, 0.40
            )

            GameTooltip:AddLine(
                allChars
                    and "Scope: All Characters"
                    or "Scope: Current Character",
                1, 1, 1
            )

            GameTooltip:AddLine(
                "Deletes completed and closed orders.",
                0.8, 0.8, 0.8,
                true
            )

            GameTooltip:AddLine(
                "Active orders will be preserved.",
                0.33, 0.87, 0.53,
                true
            )

            GameTooltip:Show()

        end

    )

    panel.resetHistory:SetScript(

        "OnLeave",

        function()

            GameTooltip:Hide()

        end

    )

    local footer = Label(
        panel,
        nil,
        14, -702, 572,

        GRAY ..
        "NewCraft+ v" ..
        VERSION ..
        " | Verified via My Orders" ..
        END
    )

    footer:SetJustifyH("CENTER")

    if UISpecialFrames then

        table.insert(
            UISpecialFrames,
            "NewCraftOrderHistory91Panel"
        )
    end

    panel:Hide()
end

-- ================================================================
-- REFRESH ORDER HISTORY
-- ================================================================

refresh = function()

    if not panel
        or not panel:IsShown() then

        return
    end

    local rows = CharacterRecords()
    local s = Stats(rows)
    local settings = DB()

    -- Validate currently selected crafter.

    local valid = false

    for _, v in ipairs(Crafters(rows)) do

        if v == crafterFilter then
            valid = true
        end
    end

    if not valid then
        crafterFilter = "All"
    end

    local filtered = Filter(rows)

    local maxPage = math.max(
        1,
        math.ceil(#filtered / PER_PAGE)
    )

    page = math.max(
        1,
        math.min(page, maxPage)
    )

    -- ============================================================
    -- CHARACTER FILTER
    -- ============================================================

    panel.character.text:SetText(

        allChars
        and "All Characters"
        or "Current Character"
    )

    -- ============================================================
    -- MAIN STATISTICS
    -- ============================================================

    panel.tiles[1]:SetText(
        GOLD .. s.completed .. END
    )

    panel.tiles[2]:SetText(
        GREEN .. Money(s.savings) .. END
    )

    panel.tiles[3]:SetText(
        GOLD .. s.active .. END
    )

    panel.tiles[4]:SetText(
        Money(s.commission)
    )

    -- ============================================================
    -- EXTENDED STATISTICS
    -- ============================================================

    panel.breakdown:SetText(

        GRAY .. "NEW CRAFT: " .. END ..
        GOLD .. s.new .. END ..

        GRAY .. "     RECRAFT: " .. END ..
        GOLD .. s.recraft .. END ..

        GRAY .. "     PVP: " .. END ..
        GOLD .. s.pvp .. END
    )

    panel.average:SetText(

        GRAY ..
        "AVERAGE COMMISSION: " ..
        END ..

        GREEN ..

        (
            s.priced > 0

            and Money(s.commission / s.priced)

            or "--"
        ) ..

        END
    )

    panel.time:SetText(

        GRAY ..
        "AVG. TIME TO VERIFIED COMPLETION: " ..
        END ..

        GOLD ..

        (
            s.timed > 0

            and Duration(s.time / s.timed)

            or "--"
        ) ..

        END ..

        GRAY ..
        " (" .. s.timed .. " orders)" ..
        END
    )

    panel.favorite:SetText(

        GRAY ..
        "FAVORITE CRAFTER: " ..
        END ..

        GOLD ..
        s.favorite ..
        END ..

        (
            s.favoriteCount > 0

            and " (" .. s.favoriteCount .. ")"

            or ""
        )
    )

    panel.note:SetText(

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

    -- ============================================================
    -- FILTER BUTTONS
    -- ============================================================

    panel.date.text:SetText(dateFilter)

    panel.status.text:SetText(
        "Status: " .. statusFilter
    )

    panel.kind.text:SetText(
        "Type: " .. typeFilter
    )

    panel.crafter.text:SetText(
        "Crafter: " .. crafterFilter
    )

    -- ============================================================
    -- NOTIFICATION SETTINGS
    -- ============================================================

    panel.alerts.text:SetText(

        "Alerts: " ..

        (
            settings.alerts
            and "ON"
            or "OFF"
        )
    )

    panel.sound.text:SetText(

        "Sound: " ..

        (
            settings.sound
            and "ON"
            or "OFF"
        )
    )

    -- ============================================================
    -- EMPTY / FILTERED HISTORY
    -- ============================================================

    panel.empty:SetText(

        GRAY ..

        (
            #rows == 0

            and "No orders recorded yet."

            or "No matching orders."
        ) ..

        END
    )

    panel.empty:SetShown(
        #filtered == 0
    )

    -- ============================================================
    -- UPDATE ORDER ROWS
    -- ============================================================

    for i, row in ipairs(panel.rows) do

        local r =
            filtered[(page - 1) * PER_PAGE + i]

        row.record = r

        row:SetShown(r ~= nil)

        if r then

            local state = Status(r)

            local hex = StatusColor(state)

            row.statusStrip:SetColorTexture(

                tonumber(hex:sub(5, 6), 16) / 255,

                tonumber(hex:sub(7, 8), 16) / 255,

                tonumber(hex:sub(9, 10), 16) / 255,

                1

            )


            row.icon:SetTexture(
                H.GetHistoryItemIcon(r)
            )

            row.name:SetText(

                PURPLE ..

                (r.name or "Unknown item") ..

                END
            )

            row.detail:SetText(

                HistoryKindColor(r.kind) ..

                (r.kind or "Unknown") ..

                END ..

                GRAY ..

                (
                    r.level

                    and " / ilvl " .. r.level

                    or ""
                ) ..

                " / " ..

                (r.crafter or "Unknown") ..

                END
            )

            row.date:SetText(

                GRAY ..

                (
                    Num(r.created)

                    and date(
                        "%d.%m.%Y %H:%M",
                        r.created
                    )

                    or "Unknown"
                ) ..

                " / " ..

                (r.character or "Unknown") ..

                END
            )

            row.money:SetText(
                Money(r.commission)
            )

            row.status:SetText(

                StatusColor(state) ..

                state ..

                END
            )

            local saved = Saved(r)

            row.save:SetText(

                saved ~= nil

                and GREEN ..
                    "Saved " ..
                    Money(saved) ..
                    END

                or ""
            )
        end
    end

    -- ============================================================
    -- PAGINATION
    -- ============================================================

    panel.pages:SetText(

        #filtered ..

        " / " ..

        #rows ..

        " orders | " ..

        page ..

        " / " ..

        maxPage
    )

    Paint(
        panel.prev,
        page > 1
    )

    Paint(
        panel.next,
        page < maxPage
    )
end

-- ================================================================
-- CUSTOMER COMPLETION NOTIFICATION
-- ================================================================

-- NC_COMPLETION_COMPACT_V1
local function Notify(title, detail, record, count, preview, mailHint)

    local s = preview
        and { alerts = true, sound = true }
        or DB()

    if not s.alerts then return end

    if preview then

        Print(
            GOLD ..
            "Completion preview - no order data changed." ..
            END
        )

    else

        Print(
            (mailHint and GOLD or GREEN) .. title ..
            END ..
            " - " ..
            detail
        )

    end

    -- Preserve original completion sound.

    if s.sound
        and type(PlaySound) == "function"
        and SOUNDKIT then

        local id =
            SOUNDKIT.UI_EPICLOOT_TOAST
            or SOUNDKIT.READY_CHECK

        if id then
            pcall(PlaySound, id, "Master")
        end

    end

    local media =
        "Interface\\AddOns\\" ..
        ADDON_NAME ..
        "\\Media\\"

    -- ============================================================
    -- CREATE NOTIFICATION
    -- ============================================================

    if not toast then

        toast = CreateFrame(
            "Frame",
            "NewCraftHistoryCompletedToast",
            UIParent,
            "BackdropTemplate"
        )

        toast:Hide()

        toast:SetSize(390, 154)
        toast:SetPoint("TOP", 0, -150)
        toast:SetFrameStrata("HIGH")
        toast:SetClampedToScreen(true)

        Backdrop(
            toast,
            0.035, 0.035, 0.045,
            241/255, 196/255, 15/255
        )

        local function Line(y)

            local t = toast:CreateTexture(
                nil,
                "ARTWORK"
            )

            t:SetPoint("TOPLEFT", 12, -y)
            t:SetPoint("TOPRIGHT", -12, -y)
            t:SetHeight(1)

            t:SetColorTexture(
                241/255,
                196/255,
                15/255,
                0.4
            )

        end

        -- ========================================================
        -- HEADER
        --
        -- VisualIdentity supplies original logo and movable header.
        -- ========================================================

        toast.title = Label(
            toast,
            "GameFontNormalLarge",
            46, -12, 300,
            "NewCraft+"
        )

        CloseButton(
            toast,
            358, -6,
            function()
                toast:Hide()
            end
        )

        Line(39)

        -- ========================================================
        -- ITEM INFORMATION
        -- Click to open Order History.
        -- ========================================================

        local row = CreateFrame(
            "Button",
            nil,
            toast
        )

        row:SetPoint("TOPLEFT", 12, -43)
        row:SetPoint("TOPRIGHT", -12, -43)
        row:SetHeight(62)

        row:RegisterForClicks("LeftButtonUp")

        row:SetScript("OnClick", function()

            toast:Hide()
            H.Open()

        end)

        row:SetScript("OnEnter", function(self)

            GameTooltip:SetOwner(
                self,
                "ANCHOR_BOTTOM"
            )

            GameTooltip:SetText(
                "Open Order History"
            )

            GameTooltip:Show()

        end)

        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        -- ITEM ICON

        toast.itemIcon = row:CreateTexture(
            nil,
            "ARTWORK"
        )

        toast.itemIcon:SetSize(44, 44)
        toast.itemIcon:SetPoint("LEFT", 0, 0)

        toast.itemIcon:SetTexCoord(
            0.07, 0.93,
            0.07, 0.93
        )

        -- ORDER COMPLETED

        toast.status = Label(
            row,
            "GameFontNormal",
            54, -3, 270,
            ""
        )

        toast.status:SetTextColor(
            0.333,
            0.867,
            0.533
        )

        -- ITEM NAME

        toast.detail = Label(
            row,
            "GameFontHighlight",
            54, -23, 260,
            ""
        )

        toast.detail:SetWordWrap(true)
        toast.detail:SetHeight(28)
        toast.detail:SetJustifyV("TOP")

        -- ========================================================
        -- GREEN COMPLETION CHECKMARK
        -- Reuse original NewCraft progress icons.
        -- ========================================================

        local ring = row:CreateTexture(
            nil,
            "ARTWORK"
        )

        ring:SetSize(35, 35)
        ring:SetPoint("RIGHT", 0, 0)

        ring:SetTexture(
            media .. "NCProgressRingV4.tga"
        )

        ring:SetVertexColor(
            0.333,
            0.867,
            0.533
        )

        local check = row:CreateTexture(
            nil,
            "OVERLAY"
        )

        check:SetSize(19, 19)

        check:SetPoint(
            "CENTER",
            ring,
            "CENTER"
        )

        check:SetTexture(
            media .. "NCProgressCheckV4.tga"
        )

        check:SetVertexColor(
            0.333,
            0.867,
            0.533
        )

        toast.completionRing = ring
        toast.completionCheck = check

        Line(112)

        -- ========================================================
        -- MAILBOX INFORMATION
        -- ========================================================

        local footer = CreateFrame(
            "Frame",
            nil,
            toast
        )

        footer:SetPoint("TOPLEFT", 12, -120)
        footer:SetPoint("BOTTOMRIGHT", -12, 9)

        local bg = footer:CreateTexture(
            nil,
            "BACKGROUND"
        )

        bg:SetAllPoints()

        bg:SetColorTexture(
            0.08,
            0.08,
            0.09,
            1
        )

        -- NC_COMPLETION_COMPACT_V2
        -- NEWCRAFT OUTLINE MAIL ICON

        local mail = CreateFrame(
            "Frame",
            nil,
            footer
        )

        mail:SetSize(20, 15)

        mail:SetPoint(
            "CENTER",
            footer,
            "CENTER",
            -120,
            0
        )

        toast.mailIcon = mail

        local function MailLine(x1, y1, x2, y2)

            local line = mail:CreateLine(
                nil,
                "ARTWORK"
            )

            line:SetThickness(2)

            line:SetColorTexture(
                241/255,
                196/255,
                15/255,
                1
            )

            line:SetStartPoint(
                "CENTER",
                mail,
                x1,
                y1
            )

            line:SetEndPoint(
                "CENTER",
                mail,
                x2,
                y2
            )

        end

        -- Envelope outline.

        MailLine(-9, 6.5, 9, 6.5)
        MailLine(9, 6.5, 9, -6.5)
        MailLine(9, -6.5, -9, -6.5)
        MailLine(-9, -6.5, -9, 6.5)

        -- Envelope flap.

        MailLine(-9, 6.5, 0, -1)
        MailLine(0, -1, 9, 6.5)

        -- NC_COMPLETION_COMPACT_V3
        -- NC_COMPLETION_COMPACT_V4
        -- NC_COMPLETION_COMPACT_V5
        -- SINGLE LINE MAILBOX INFORMATION

        toast.readyText = Label(
            footer,
            "GameFontHighlightSmall",
            0, 0, 330,
            ""
        )

        toast.readyText:ClearAllPoints()

        toast.readyText:SetPoint(
            "CENTER",
            footer,
            "CENTER",
            0,
            0
        )

        toast.readyText:SetHeight(25)

        toast.readyText:SetJustifyH("LEFT")
        toast.readyText:SetJustifyV("MIDDLE")

        toast.readyText:SetWordWrap(false)

        toast.readyText:SetTextColor(
            1, 1, 1
        )

        local font, size, flags =
            toast.readyText:GetFont()

        toast.mailBaseFont = font
        toast.mailBaseSize = size
        toast.mailBaseFlags = flags or ""

    end

    -- ============================================================
    -- REAL ITEM DATA
    -- ============================================================

    local multiple = (count or 1) > 1

    local icon =
        record and record.icon
        or 134400

    local link =
        record and record.itemLink

    local itemColor

    if type(link) == "string" then

        itemColor = link:match(
            "^|c(%x%x%x%x%x%x%x%x)"
        )

        if not itemColor then

            local quality = tonumber(
                link:match("^|cnIQ(%d+):")
            )

            local c =
                quality
                and ITEM_QUALITY_COLORS
                and ITEM_QUALITY_COLORS[quality]

            if c and type(c.hex) == "string" then

                itemColor =
                    c.hex:match(
                        "^|c(%x%x%x%x%x%x%x%x)"
                    )
                    or c.hex:match(
                        "^(%x%x%x%x%x%x%x%x)$"
                    )

            end

        end

        if C_Item
            and type(C_Item.GetItemIconByID) == "function" then

            local ok, texture = pcall(
                C_Item.GetItemIconByID,
                link
            )

            if ok and texture then
                icon = texture
            end

        end

    end

    if not itemColor
        and record
        and record.recipeID
        and C_Spell
        and type(C_Spell.GetSpellTexture) == "function"
        and icon == 134400 then

        local ok, texture = pcall(
            C_Spell.GetSpellTexture,
            record.recipeID
        )

        if ok and texture then
            icon = texture
        end

    end

    local name = tostring(
        detail or "Crafting order"
    )

    if preview and not multiple then
        itemColor = "ffa335ee"
    end

    -- ============================================================
    -- UPDATE NOTIFICATION CONTENT
    -- ============================================================

    toast.itemIcon:SetTexture(
        mailHint
        and "Interface\\Icons\\INV_Letter_01"
        or (multiple and 134939 or icon)
    )

    toast.status:SetText(title)

    if mailHint then

        toast.status:SetTextColor(
            241/255,
            196/255,
            15/255
        )

        toast.completionRing:Hide()
        toast.completionCheck:Hide()

    else

        toast.status:SetTextColor(
            0.333,
            0.867,
            0.533
        )

        toast.completionRing:Show()
        toast.completionCheck:Show()

    end

    toast.detail:SetText(
        itemColor
        and ("|c" .. itemColor .. name .. END)
        or name
    )


    -- NC COMPLETION V5 - CENTERED ITEM INFORMATION

    local itemRow = toast.status:GetParent()

    toast.status:ClearAllPoints()
    toast.detail:ClearAllPoints()

    toast.status:SetPoint(
        "TOPLEFT",
        itemRow,
        "TOPLEFT",
        54,
        -13
    )

    toast.detail:SetPoint(
        "TOPLEFT",
        itemRow,
        "TOPLEFT",
        54,
        -33
    )

    -- ============================================================
    -- COMPACT MAILBOX MESSAGE
    -- ============================================================

    local message

    if mailHint then

        message =
            "|cFFFFFFFFCheck your mailbox for your crafting order.|r"

    elseif multiple then

        message =
            "|cFF55DD88Your items are ready!|r " ..
            "|cFFFFFFFFCheck your mailbox to collect them.|r"

    else

        message =
            "|cFF55DD88Your item is ready!|r " ..
            "|cFFFFFFFFCheck your mailbox to collect it.|r"

    end

    local text = toast.readyText

    -- Restore original font before measuring.

    local font = toast.mailBaseFont
    local size = toast.mailBaseSize + 1
    local flags = toast.mailBaseFlags

    text:SetFont(
        font,
        size,
        flags
    )

    text:SetWidth(1000)
    text:SetText(message)

    -- ============================================================
    -- CENTER ICON AND TEXT AS ONE GROUP
    -- ============================================================

    if toast.mailIcon then

        local mail = toast.mailIcon
        local footer = mail:GetParent()

        local iconWidth = 20
        local gap = 8
        local available = 334

        mail:SetSize(iconWidth, 15)

        local function Measure()

            if type(text.GetUnboundedStringWidth) == "function" then
                return text:GetUnboundedStringWidth()
            end

            return text:GetStringWidth()

        end

        local textWidth = Measure()

        -- Automatically fit longer messages on one line.

        local minimum = math.min(
            size,
            8
        )

        while textWidth > available
            and size > minimum do

            size = math.max(
                minimum,
                size - 0.5
            )

            text:SetFont(
                font,
                size,
                flags
            )

            textWidth = Measure()

        end

        textWidth = math.ceil(
            math.min(
                textWidth + 2,
                available
            )
        )

        local totalWidth =
            iconWidth +
            gap +
            textWidth

        -- Position mailbox icon.

        mail:ClearAllPoints()

        mail:SetPoint(
            "LEFT",
            footer,
            "CENTER",
            -totalWidth / 2,
            0
        )

        -- Position message.

        text:ClearAllPoints()

        text:SetWidth(textWidth)

        text:SetPoint(
            "LEFT",
            mail,
            "RIGHT",
            gap,
            0
        )

    end

    -- NC_COMPLETION_CLEAN_MINIMAL_V6
    -- Visual-only layout. Existing V3 notification state is untouched.

    toast.itemIcon:Hide()

    local rowV6 = toast.status:GetParent()

    -- ============================================================
    -- LEFT-ALIGNED STATUS
    -- ============================================================

    toast.status:ClearAllPoints()

    toast.status:SetPoint(
        "TOPLEFT",
        rowV6,
        "TOPLEFT",
        8,
        -13
    )

    toast.status:SetWidth(304)
    toast.status:SetWordWrap(false)

    -- ============================================================
    -- LEFT-ALIGNED ITEM NAME / INFORMATION
    -- ============================================================

    toast.detail:ClearAllPoints()

    toast.detail:SetPoint(
        "TOPLEFT",
        rowV6,
        "TOPLEFT",
        8,
        -33
    )

    toast.detail:SetWidth(304)
    toast.detail:SetHeight(28)
    toast.detail:SetWordWrap(true)

    -- Slightly larger typography.

    local statusFont, _, statusFlags =
        toast.status:GetFont()

    local detailFont, _, detailFlags =
        toast.detail:GetFont()

    if statusFont then

        toast.status:SetFont(
            statusFont,
            13,
            statusFlags or ""
        )

    end

    if detailFont then

        toast.detail:SetFont(
            detailFont,
            13,
            detailFlags or ""
        )

    end

    -- ============================================================
    -- GREEN CHECKMARK
    -- ============================================================

    local ringV6 = toast.completionRing
    local checkV6 = toast.completionCheck

    ringV6:ClearAllPoints()

    ringV6:SetPoint(
        "RIGHT",
        rowV6,
        "RIGHT",
        -8,
        0
    )

    ringV6:SetSize(35, 35)
    checkV6:SetSize(19, 19)

    -- ============================================================
    -- GOLD OUTLINE MAIL ICON
    --
    -- Native WoW line drawing.
    -- No external texture or new media file required.
    -- ============================================================

    if not toast.cleanMailV6 then

        local badge = CreateFrame(
            "Frame",
            nil,
            rowV6
        )

        badge:SetSize(35, 35)

        badge:SetPoint(
            "RIGHT",
            rowV6,
            "RIGHT",
            -8,
            0
        )

        local function Stroke(x1, y1, x2, y2)

            local line = badge:CreateLine(
                nil,
                "ARTWORK"
            )

            line:SetThickness(2.5)

            line:SetColorTexture(
                241/255,
                196/255,
                15/255,
                1
            )

            line:SetStartPoint(
                "CENTER",
                badge,
                x1,
                y1
            )

            line:SetEndPoint(
                "CENTER",
                badge,
                x2,
                y2
            )

        end

        -- Envelope outline.

        Stroke(-15, 10, 15, 10)
        Stroke(15, 10, 15, -10)
        Stroke(15, -10, -15, -10)
        Stroke(-15, -10, -15, 10)

        -- Envelope flap.

        Stroke(-15, 10, 0, -2)
        Stroke(0, -2, 15, 10)

        toast.cleanMailV6 = badge

    end

    -- ============================================================
    -- NOTIFICATION COLOR AND ICON
    -- ============================================================

    if mailHint then

        -- CRAFTING MAIL RECEIVED

        ringV6:Hide()
        checkV6:Hide()

        toast.cleanMailV6:Show()

        toast.status:SetTextColor(
            241/255,
            196/255,
            15/255
        )

        toast.detail:SetTextColor(
            1, 1, 1
        )

        toast.detail:SetText(name)

    else

        -- ORDER COMPLETED

        toast.cleanMailV6:Hide()

        ringV6:Show()
        checkV6:Show()

        toast.status:SetTextColor(
            0.333,
            0.867,
            0.533
        )

        toast.detail:SetTextColor(
            1, 1, 1
        )

        if multiple then

            toast.detail:SetText(name)

        else

            toast.detail:SetText(
                "|cFFA335EE" ..
                name ..
                "|r"
            )

        end

    end

    -- NC_COMPLETION_CLEAN_MINIMAL_V7

    -- ============================================================
    -- VARIANT B - CENTERED FOOTER WITHOUT MAIL ICON
    -- ============================================================

    local footerV7 = toast.readyText:GetParent()

    toast.mailIcon:Hide()

    toast.readyText:ClearAllPoints()

    toast.readyText:SetPoint(
        "CENTER",
        footerV7,
        "CENTER",
        0,
        0
    )

    toast.readyText:SetWidth(346)
    toast.readyText:SetHeight(25)

    toast.readyText:SetJustifyH("CENTER")
    toast.readyText:SetJustifyV("MIDDLE")
    toast.readyText:SetWordWrap(false)

    toast.readyText:SetTextColor(
        1, 1, 1
    )

    local footerSizeV7 =
        toast.mailBaseSize + 1

    toast.readyText:SetFont(
        toast.mailBaseFont,
        footerSizeV7,
        toast.mailBaseFlags
    )

    if mailHint then

        toast.readyText:SetText(
            "Check your mailbox for your crafting order."
        )

    elseif multiple then

        toast.readyText:SetText(
            "Your items are ready for collection in your mailbox."
        )

    else

        toast.readyText:SetText(
            "Your item is ready for collection in your mailbox."
        )

    end

    -- Fit the text to the footer without changing alignment.

    local function MeasureFooterV7()

        if type(
            toast.readyText.GetUnboundedStringWidth
        ) == "function" then

            return toast.readyText:GetUnboundedStringWidth()

        end

        return toast.readyText:GetStringWidth()

    end

    local minimumV7 = math.min(
        footerSizeV7,
        9
    )

    while MeasureFooterV7() > 342
        and footerSizeV7 > minimumV7 do

        footerSizeV7 = math.max(
            minimumV7,
            footerSizeV7 - 0.5
        )

        toast.readyText:SetFont(
            toast.mailBaseFont,
            footerSizeV7,
            toast.mailBaseFlags
        )

    end

    -- ============================================================
    -- HIGH RESOLUTION STATUS ICONS
    -- ============================================================

    if not toast.cleanStatusV7 then

        local rowV7 =
            toast.status:GetParent()

        local statusIcon =
            rowV7:CreateTexture(
                nil,
                "OVERLAY"
            )

        statusIcon:SetSize(40, 40)

        statusIcon:SetPoint(
            "CENTER",
            toast.completionRing,
            "CENTER",
            0,
            0
        )

        toast.cleanStatusV7 = statusIcon

    end

    -- Hide all original low-resolution status graphics.

    toast.itemIcon:Hide()

    toast.completionRing:Hide()
    toast.completionCheck:Hide()

    toast.cleanMailV6:Hide()

    -- Both new icons use the same position and dimensions.

    toast.cleanStatusV7:SetTexture(

        media ..

        (
            mailHint
            and "NCMailCleanV7.tga"
            or "NCCheckCleanV7.tga"
        )

    )

    toast.cleanStatusV7:Show()

    -- Preserve existing NewCraft branding and position management.

    local V = NC.VisualIdentity

    if V and type(V.PrepareWindow) == "function" then
        V.PrepareWindow(toast)
    end

    toast:Show()

    -- ============================================================
    -- AUTO HIDE
    -- Preserve protection against overlapping timers.
    -- ============================================================

    toast.generation =
        (toast.generation or 0) + 1

    local generation = toast.generation

    C_Timer.After(10, function()

        if toast.generation == generation then
            toast:Hide()
        end

    end)

end

-- ================================================================
-- PRIVATE DEVELOPER PREVIEW
-- No order creation or history modification.
-- ================================================================

local function PreviewCompletion(message)

    if NC.IsPrivateEdition ~= true
        or type(NC.IsDeveloperMode) ~= "function"
        or not NC.IsDeveloperMode() then

        Print(
            "Enable Developer Mode with /ncdebug on first."
        )

        return

    end

    if InCombatLockdown and InCombatLockdown() then

        Print("Preview is unavailable in combat.")

        return

    end

    if (message or ""):lower():match("^%s*mail%s*$") then

        Notify(
            "CRAFTING MAIL RECEIVED",
            "Your order may be ready!",
            nil,
            1,
            true,
            true
        )

    elseif (message or ""):lower():match("^%s*multi%s*$") then

        Notify(
            "ORDERS COMPLETED",
            "3 crafting orders completed.",
            nil,
            3,
            true
        )

    else

        Notify(
            "ORDER COMPLETED",
            "Adherent's Silken Shroud",
            {
                recipeID = 1228950,
                crafter = "Azeriteslock-Drak'thul"
            },
            1,
            true
        )

    end

end

if NC.IsPrivateEdition == true then

    SLASH_NEWCRAFTCOMPLETIONPREVIEW1 =
        "/nccompletiontest"

    SlashCmdList.NEWCRAFTCOMPLETIONPREVIEW =
        PreviewCompletion

end

-- NC_SMART_MAIL_RENDERER_V1

function H.ShowCraftingMailHint()

    local s = DB()

    if not s.alerts then
        return false, "Alerts disabled"
    end

    -- Do not replace a currently visible completion notification.

    if toast and toast:IsShown() then
        return false, "Notification busy"
    end

    Notify(
        "CRAFTING MAIL RECEIVED",
        "Your order may be ready!",
        nil,
        1,
        false,
        true
    )

    return true

end

-- ================================================================
-- UNIQUE NOTIFICATION KEY
-- ================================================================

local function Key(r)

    if r.localID and r.characterGUID then

        return "verified175:" .. r.characterGUID ..
            ":" ..
            tostring(r.localID)
    end
end

-- ================================================================
-- SMART ORDER TRACKING
--
-- Only inspect confirmed records from OrderHistory.lua.
-- No automatic server requests.
-- No duplicate notifications.
-- No notifications for historical completed orders
-- during the first installation.
-- ================================================================

-- ================================================================
-- COMPLETION PROTECTION 174
-- Persistent duplicate protection using local and native IDs.
-- ================================================================

local completionPrimed174 = false

local completionSession174 = 0

local nativeStatus174 = "No native completion observed"

local function NativeKey174(r)

    if not r.characterGUID
        or not r.orderID then

        return nil

    end

    local id = tostring(r.orderID)

    if not id:match("^%d+$")
        or id == "0" then

        return nil

    end

    return "verifiedNative175:" ..

        r.characterGUID ..

        ":" ..

        id

end

local function Seen174(s, r)

    local localKey = Key(r)

    local nativeKey = NativeKey174(r)

    return (

        localKey and s.seen[localKey]

    ) or (

        nativeKey and s.seen[nativeKey]

    ) or false

end

local function Mark174(s, r)

    local localKey = Key(r)

    local nativeKey = NativeKey174(r)

    if localKey then

        s.seen[localKey] = true

    end

    if nativeKey then

        s.seen[nativeKey] = true

    end

end

-- ================================================================
-- NC_NOTIFICATION_PRIORITY_V2
-- Shared protection for native and delivered completions.
-- ================================================================

function H.MailPrioritySeenV2(record)

    if type(record) ~= "table" then
        return false
    end

    return Seen174(DB(), record)

end

local function MailCoveredV2(record)

    local M = NC.SmartMailDetection

    if not M
        or type(M.OnVerified) ~= "function" then

        return false

    end

    local ok, covered = pcall(
        M.OnVerified,
        record
    )

    -- NC_NOTIFICATION_PRIORITY_V3

    if ok and covered == true then

        Mark174(DB(), record)

        record.ncDeliveryPending = nil

        return true

    end

    return false

end

local function NativeEligible174(r, session)

    if r.status ~= "Completed" then

        return false, "Order not completed"

    end

    if not NativeKey174(r) then

        return false, "Missing native Order ID"

    end

    if r.completion174Silent then

        return false,

            "Already completed when first identified"

    end

    if not Num(r.completedSeen)
        or r.completedSeen < session then

        return false, "Historical completion"

    end

    return true, r.completionSource176 or "Native completion verified"

end

-- NC_DELIVERY_RENDERER_V1

function H.ShowDeliveredCompletions()

    local s = DB()
    local guid = UnitGUID("player")
    local fresh = {}

    for _, r in ipairs(RawRecords()) do

        if r.characterGUID == guid
            and r.ncDeliveryPending then

            if Seen174(s, r)
                or r.status == "Canceled"
                or r.status == "Rejected"
                or r.status == "Expired" then

                r.ncDeliveryPending = nil

            else

                if not MailCoveredV2(r) then fresh[#fresh + 1] = r end

            end

        end

    end

    if #fresh == 0 then return end

    if s.alerts then

        if #fresh == 1 then

            Notify(
                "ORDER COMPLETED",
                fresh[1].name or "Crafting order",
                fresh[1]
            )

        else

            Notify(
                "ORDERS COMPLETED",
                #fresh .. " crafting orders completed.",
                nil,
                #fresh
            )

        end

    end

    for _, r in ipairs(fresh) do

        Mark174(s, r)
        r.ncDeliveryPending = nil

    end

end

function H.NotifyCrafterCompletion(record)

    -- A peer message is not proof of native fulfillment.
    -- Only Scan() may display a completion notification.

    return false, "Waiting for native Fulfilled state"

end

-- ================================================================
-- NATIVE HISTORY OBSERVER
-- ================================================================

local offlineChecked176 = false

local function Name176(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end

    if not name:find("-", 1, true) then
        name = name .. "-" .. GetNormalizedRealmName()
    end

    return name:gsub("[%s']", ""):lower()
end

local function ReconcileOffline176(rows, guid)
    local db = NewCraftOrderPlusDB
    local earnings = db and db.crafterEarnings130

    if not earnings
        or type(earnings.records) ~= "table" then
        return
    end

    local byID = {}

    for _, e in pairs(earnings.records) do
        if type(e) == "table" and e.id then
            local id = tostring(e.id)

            if byID[id] ~= nil then
                byID[id] = false
            else
                byID[id] = e
            end
        end
    end

    for _, r in ipairs(rows) do

        if r.characterGUID == guid
            and NativeKey174(r)
            and not r.completion174Silent
            and (
                r.status == "Pending"
                or r.status == "Submitted"
                or r.status == "In progress"
                or r.status == "Unverified"
            ) then

            local e = byID[tostring(r.orderID)]
            local customer = Name176(r.character)
            local crafter = Name176(r.crafter)

            if e and customer and crafter
                and Name176(e.customer) == customer
                and Name176(e.crafter) == crafter
                and Num(e.recipe)
                and e.recipe == r.recipeID
                and Num(e.commission)
                and e.commission == r.commission
                and Num(e.time)
                and Num(r.created)
                and e.time >= r.created
                and e.time <= Now() then

                r.status = "Completed"
                r.completedSeen = Now()
                r.lastSeen = r.completedSeen

                r.completionSource176 =
                    "Local crafter fulfillment"

            end
        end
    end
end

local function Scan()

    local guid = UnitGUID("player")

    if not guid then

        return

    end

    local s = DB()

    local rows = RawRecords()

    if not completionPrimed174 then

        completionSession174 = Now()

        -- Existing completed orders are historical.
        -- Never replay them during login or reload.

        for _, r in ipairs(rows) do

            if r.status == "Completed" then

                Mark174(s, r)

            end

        end

        s.initialized = true

        completionPrimed174 = true

        nativeStatus174 = "Historical completions suppressed"

        return

    end

    if not offlineChecked176 then
        offlineChecked176 = true
        ReconcileOffline176(rows, guid)
    end

    local fresh = {}

    for _, r in ipairs(rows) do

        if r.status == "Completed" then

            if Seen174(s, r) then

                Mark174(s, r)

            else

                local eligible, reason =

                    NativeEligible174(

                        r,

                        completionSession174

                    )

                Mark174(s, r)

                if r.characterGUID == guid then

                    nativeStatus174 = reason

                    if eligible and s.alerts then

                        if not MailCoveredV2(r) then fresh[#fresh + 1] = r end

                    end

                end

            end

        end

    end

    if #fresh == 1 then

        Notify(

            "ORDER COMPLETED",

            fresh[1].name or "Crafting order", fresh[1]
        )

    elseif #fresh > 1 then

        Notify(

            "ORDERS COMPLETED",

            #fresh .. " crafting orders completed.", nil, #fresh
        )

    end

end

-- ================================================================
-- NOTIFICATION PROTECTION TESTS
-- Uses temporary tables only.
-- ================================================================

local function TestNotifications174()

    local fakeDB = {

        seen = {}

    }

    local first = {

        characterGUID = "Player-174-Test",

        localID = 1,

        orderID = "5001",

        status = "Completed",

        completedSeen = 1000

    }

    local same = {

        characterGUID = first.characterGUID,

        localID = 2,

        orderID = first.orderID,

        status = "Completed",

        completedSeen = 1000

    }

    local other = {

        characterGUID = first.characterGUID,

        localID = 3,

        orderID = "5002",

        status = "Completed",

        completedSeen = 1000

    }

    local tests = {}

    local function Add(name, result)

        tests[#tests + 1] = {

            name,

            result == true

        }

    end

    Add(

        "First notification accepted",

        not Seen174(fakeDB, first)

    )

    Mark174(fakeDB, first)

    Add(

        "Repeated local notification blocked",

        Seen174(fakeDB, first)

    )

    Add(

        "Duplicate native Order ID blocked",

        Seen174(fakeDB, same)

    )

    Add(

        "Different Order ID remains eligible",

        not Seen174(fakeDB, other)

    )

    Add(

        "Fresh native completion accepted",

        NativeEligible174(first, 900)

    )

    Add(

        "Historical completion rejected",

        not NativeEligible174(first, 1100)

    )

    first.completion174Silent = true

    Add(

        "First-seen completed order suppressed",

        not NativeEligible174(first, 900)

    )

    first.completion174Silent = nil

    first.status = "Submitted"

    Add(

        "Submission cannot trigger native completion",

        not NativeEligible174(first, 900)

    )

    return tests

end

-- ================================================================
-- COMPLETION DIAGNOSTICS
-- ================================================================

local previousCompletion174 =

    SlashCmdList.NEWCRAFTCOMPLETION173

SlashCmdList.NEWCRAFTCOMPLETION173 = function(msg)

    local cmd = (msg or "")

        :lower()

        :match("^%s*(.-)%s*$")

    if cmd == "test" then

        local tests = H.TestCompletionMatching174()

        for _, result in ipairs(

            TestNotifications174()

        ) do

            tests[#tests + 1] = result

        end

        local passed = 0

        Print(GOLD .. "Completion Protection 174" .. END)

        for _, result in ipairs(tests) do

            if result[2] then

                passed = passed + 1

                Print(

                    GREEN .. "[PASS] " ..

                    END .. result[1]

                )

            else

                Print(

                    RED .. "[FAIL] " ..

                    END .. result[1]

                )

            end

        end

        Print(

            (

                passed == #tests

                and GREEN

                or RED

            ) ..

            passed ..

            "/" ..

            #tests ..

            " tests passed." ..

            END

        )

        Print(

            GRAY ..

            "No real orders or materials used." ..

            END

        )

        return

    end

    if previousCompletion174 then

        previousCompletion174(msg)

    end

    Print(

        "Native completion: " ..

        nativeStatus174

    )

    local guid = UnitGUID("player")

    local bound, unbound = 0, 0

    for _, r in ipairs(RawRecords()) do

        if r.characterGUID == guid

            and (

                r.status == "Submitted"

                or r.status == "Pending"

                or r.status == "In progress"

                or r.status == "Unverified"

            ) then

            if NativeKey174(r) then

                bound = bound + 1

            else

                unbound = unbound + 1

            end

        end

    end

    Print(

        "Active orders with native ID: " ..

        bound

    )

    Print(

        "Active orders awaiting native ID: " ..

        unbound

    )

end

-- ================================================================
-- OPEN IMPROVED HISTORY
-- ================================================================

function H.Open()

    if _G.NewCraftOrderHistoryPanel then

        _G.NewCraftOrderHistoryPanel:Hide()
    end

    Build()

    panel:Show()

    refresh()
end

-- ================================================================
-- DIAGNOSTICS
-- ================================================================

function H.Status()

    Print(

        "History Improvements v" ..

        VERSION ..

        " | Alerts: " ..

        tostring(DB().alerts) ..

        " | Sound: " ..

        tostring(DB().sound)
    )

    Print(
        "Original history engine diagnostics:"
    )

    if legacyStatus then

        legacyStatus()
    end
end

-- ================================================================
-- HISTORY COMMANDS
-- ================================================================

local prevHistory =
    SlashCmdList.NEWCRAFTORDERHISTORY

SlashCmdList.NEWCRAFTORDERHISTORY =
    function(msg, ...)

        local cmd = (msg or "")
            :lower()
            :match("^%s*(.-)%s*$")

        -- Notification preview.

        if cmd == "test" then

            if DB().alerts then

                PreviewCompletion("")

            else

                Print(
                    "Enable Alerts in Order History first."
                )
            end

        -- Original history window fallback.

        elseif cmd == "legacy" then

            if panel then

                panel:Hide()
            end

            if legacyOpen then

                legacyOpen()
            end

        -- Diagnostics.

        elseif cmd == "status" then

            H.Status()

        elseif prevHistory then

            prevHistory(msg, ...)

        else

            H.Open()
        end
    end

-- ================================================================
-- MAIN NEWCRAFT COMMANDS
-- ================================================================

local prevNCO =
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

        elseif prevNCO then

            prevNCO(msg, ...)
        end
    end

-- ================================================================
-- SMART SHOPPING VERSION FOOTER
-- ================================================================

if NC.AuctionHouse
    and type(NC.AuctionHouse.Refresh) == "function" then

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

        DB()

        Scan()



        C_Timer.After(

            0.2,

            function()



                -- NEWCRAFT CLEAN STARTUP
            end
        )

        -- Local database observation only.

        ticker = C_Timer.NewTicker(

            1,

            function()

                Scan()

                refresh()
            end
        )
    end
)