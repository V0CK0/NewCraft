-- NC_PROGRESS_SMOOTH_V4
local _, NC = ...

local S = NC.Shopping
local AH = NC.AuctionHouse

if not S or not AH then
    return
end

local GOLD = {0.945,0.769,0.059}
local GREEN = {0.33,0.87,0.53}
local GRAY = {0.45,0.45,0.45}

local WHITE =
    "Interface\\Buttons\\WHITE8X8"

local MEDIA =
    "Interface\\AddOns\\NewCraftOrderPlus\\Media\\"

-- NC_PROGRESS_ROUND_V2

local ICONS = {

    "NCProgressRecipeV4.tga",

    "NCProgressCartV4.tga",

    "NCProgressSetupV4.tga",

    "NCProgressSubmitV4.tga"

}

local SHIFT = 64

local unpack = unpack or table.unpack

-- ================================================================
-- SAFE HELPERS
-- ================================================================

local function Safe(fn, ...)

    if type(fn) ~= "function" then
        return nil
    end

    local ok, a, b = pcall(fn, ...)

    if ok and not (
        issecretvalue and issecretvalue(a)
    ) then

        return a, b

    end

end

local function RGB(text, color)

    text:SetTextColor(
        color[1],
        color[2],
        color[3]
    )

end

-- ================================================================
-- ORDER PROGRESS STRIP
-- ================================================================

local function Strip(p, top, stage, complete)

    local bar = p.NCOrderProgress4

    if not bar then

        bar = CreateFrame("Frame",nil,p)

        p.NCOrderProgress4 = bar

        bar:SetHeight(48)

        -- NC_PROGRESS_FINAL_V3

        bar.separator = bar:CreateTexture(
            nil,
            "ARTWORK"
        )

        bar.separator:SetHeight(1)

        bar.separator:SetPoint(
            "TOPLEFT",
            bar,
            "BOTTOMLEFT",
            0,-2
        )

        bar.separator:SetPoint(
            "TOPRIGHT",
            bar,
            "BOTTOMRIGHT",
            0,-2
        )

        bar.separator:SetColorTexture(
            0.40,
            0.33,
            0.10,
            1
        )

        bar.nodes = {}
        bar.lines = {}

        for i, name in ipairs({
            "Recipe",
            "Shopping",
            "Setup",
            "Submit"
        }) do

            local n = CreateFrame(
                "Frame",
                nil,
                bar,
                "BackdropTemplate"
            )

            n:SetSize(32,32)

            n.disc = n:CreateTexture(
                nil,
                "BACKGROUND"
            )

            n.disc:SetAllPoints(n)

            n.disc:SetTexture(
                MEDIA .. "NCProgressDiscV4.tga"
            )

            n.ring = n:CreateTexture(
                nil,
                "ARTWORK"
            )

            n.ring:SetAllPoints(n)

            n.ring:SetTexture(
                MEDIA .. "NCProgressRingV4.tga"
            )

            n.symbol = n:CreateTexture(
                nil,
                "OVERLAY"
            )

            n.symbol:SetSize(22,22)
            n.symbol:SetPoint("CENTER")

            n.label = bar:CreateFontString(
                nil,
                "OVERLAY",
                "GameFontNormalSmall"
            )

            n.label:SetPoint(
                "TOP",n,"BOTTOM",0,-2
            )

            n.label:SetText(name)

            bar.nodes[i] = n

            if i < 4 then

                local line = bar:CreateTexture(
                    nil,
                    "ARTWORK"
                )

                line:SetHeight(2)

                bar.lines[i] = line

            end

        end

    end

    -- Avoid unnecessary texture refresh and flickering.

    local signature = table.concat({
        p:GetWidth(),
        top,
        stage,
        complete and 1 or 0
    }, ":")

    if bar.signature == signature then

        bar:Show()

        return

    end

    bar.signature = signature

    bar:ClearAllPoints()

    bar:SetPoint(
        "TOPLEFT",p,"TOPLEFT",14,-top
    )

    bar:SetPoint(
        "TOPRIGHT",p,"TOPRIGHT",-14,-top
    )

    local width = p:GetWidth() - 28

    for i, n in ipairs(bar.nodes) do

        local done =
            complete or i < stage

        local color =
            done and GREEN
            or (i == stage and GOLD or GRAY)

        n:ClearAllPoints()

        n:SetPoint(
            "TOP",
            bar,
            "TOPLEFT",
            width * (i - 0.5) / 4,
            0
        )

        n.ring:SetVertexColor(
            color[1],
            color[2],
            color[3],
            1
        )

        n.disc:SetVertexColor(
            color[1],
            color[2],
            color[3],
            0.12
        )

        n.symbol:SetTexture(
            MEDIA ..
            (
                done
                and "NCProgressCheckV4.tga"
                or ICONS[i]
            )
        )

        n.symbol:SetVertexColor(
            color[1],
            color[2],
            color[3]
        )

        RGB(n.label,color)

    end

    for i, line in ipairs(bar.lines) do

        local color =
            (complete or i < stage)
            and GREEN
            or GRAY

        line:ClearAllPoints()

        line:SetPoint(
            "LEFT",
            bar.nodes[i],
            "RIGHT",
            4,0
        )

        line:SetPoint(
            "RIGHT",
            bar.nodes[i+1],
            "LEFT",
            -4,0
        )

        line:SetColorTexture(
            color[1],
            color[2],
            color[3],
            1
        )

    end

    bar:Show()

end

-- ================================================================
-- DYNAMIC PANEL POSITIONING
-- ================================================================

local function Points(object)

    local points = {}

    for i = 1, object:GetNumPoints() do

        points[i] = {
            object:GetPoint(i)
        }

    end

    return points

end

local function Same(a,b)

    if #a ~= #b then
        return false
    end

    for i,v in ipairs(a) do

        for j = 1,5 do

            if v[j] ~= b[i][j] then
                return false
            end

        end

    end

    return true

end

local function Apply(object,points)

    object:ClearAllPoints()

    for _,v in ipairs(points) do

        object:SetPoint(
            unpack(v,1,5)
        )

    end

end

local function Shift(p,cutoff)

    local saved = {}

    local objects = {
        p:GetRegions()
    }

    for _,o in ipairs({
        p:GetChildren()
    }) do

        objects[#objects+1] = o

    end

    for _,o in ipairs(objects) do

        if o ~= p.NCOrderProgress4
            and o.GetNumPoints
            and o.SetPoint then

            local base = Points(o)

            local moved = {}
            local changed = false

            for i,v in ipairs(base) do

                moved[i] = {
                    unpack(v,1,5)
                }

                if v[2] == p
                    and type(v[3]) == "string"
                    and v[3]:find("TOP",1,true)
                    and type(v[5]) == "number"
                    and v[5] <= -cutoff then

                    moved[i][5] =
                        v[5] - SHIFT

                    changed = true

                end

            end

            if changed then

                Apply(o,moved)

                saved[#saved+1] = {
                    object = o,
                    base = base,
                    shifted = Points(o)
                }

            end

        end

    end

    return saved

end

-- ================================================================
-- SHOPPING PROGRESS
-- ================================================================

local function MarketReady(materials)

    if type(materials) ~= "table" then
        return false
    end

    for _,m in ipairs(materials) do

        if not m.manual and m.itemID then

            local can,reason = Safe(
                S.CanSearch,m
            )

            if can == true then

                -- Purchased materials awaiting mail do not count.

                if Safe(S.GetMissing,m) ~= 0 then

                    return false

                end

            elseif reason ~= "Bind on Pickup" then

                return false

            end

        end

    end

    return true

end

-- ================================================================
-- NC_SMART_SHOPPING_SKIP
-- ================================================================

local function CraftMarketReady(form)

    -- Read the current crafting transaction.
    -- No tracking or saved shopping recipe is required.

    local plan = Safe(
        S.GetSlotPlan,
        form
    )

    if type(plan) ~= "table" then

        return false

    end

    -- If all basic reagents are already supplied
    -- in the correct quality, shopping is complete.

    local allProvided = true

    for _,slot in ipairs(plan) do

        if slot.basic and not slot.retained then

            if slot.complete ~= true
                or slot.lowQuality
                or slot.qualityUnknown then

                allProvided = false

            end

        end

    end

    if allProvided then

        return true

    end

    -- Otherwise check inventory independently of
    -- the currently allocated reagents.

    local byID = {}

    for _,slot in ipairs(plan) do

        if slot.basic
            and not slot.retained then

            local reagent =
                slot.selected

            local required =
                slot.required

            if not reagent
                or type(required) ~= "number"
                or required <= 0 then

                return false

            end

            if reagent.itemID then

                local id =
                    reagent.itemID

                local m =
                    byID[id]

                if not m then

                    m = {

                        itemID = id,

                        quality = reagent.quality,

                        required = 0

                    }

                    byID[id] = m

                end

                -- Count shared materials only once.

                m.required =
                    m.required + required

            elseif not reagent.currencyID then

                return false

            end

        end

    end

    for _,m in pairs(byID) do

        -- Physical inventory only.
        -- Pending auction mail does not count.

        if Safe(S.GetMissing,m) ~= 0 then

            local can, reason = Safe(
                S.CanSearch,
                m
            )

            -- Non-tradeable reagents belong to Setup.

            if can ~= false
                or reason ~= "Bind on Pickup" then

                return false

            end

        end

    end

    return true

end

-- ================================================================
-- CRAFTING PANEL
-- ================================================================

function NC.InitOrderProgress(p)

    if p.NCOrderProgress4Init then
        return
    end

    Shift(p,65)

    p.NCOrderProgress4Init = true

    p:SetHeight(
        p:GetHeight() + SHIFT
    )

    Strip(p,67,2,false)

end

function NC.UpdateCraftProgress(p,result)

    if not p.NCOrderProgress4Init then
        return
    end

    local form = Safe(
        S.GetCurrentForm
    )

    if not form or not result then

        p.NCOrderProgress4:Hide()

        return

    end

    local stage = 2

    if result.ready and not result.isTest then

        stage = 4

    elseif CraftMarketReady(form) then

        stage = 3

        -- Submit is enabled only by result.ready.
        -- Never bypass native Blizzard readiness.

    end

    Strip(p,67,stage,false)

end

-- ================================================================
-- SMART SHOPPING AND COMBINED SHOPPING
-- ================================================================

local oldRefresh = AH.Refresh

AH.Refresh = function(...)

    local p = _G.NewCraftShoppingPanel

    -- Restore previous anchors before refreshing.
    -- Prevent cumulative panel growth.

    if p and p.NCProgressShift4 then

        for _,s in ipairs(p.NCProgressShift4) do

            if Same(
                Points(s.object),
                s.shifted
            ) then

                Apply(s.object,s.base)

            end

        end

        if math.abs(
            p:GetHeight() -
            (p.NCProgressHeight4 + SHIFT)
        ) < 0.1 then

            p:SetHeight(
                p.NCProgressHeight4
            )

        end

        p.NCProgressShift4 = nil

    end

    oldRefresh(...)

    p = _G.NewCraftShoppingPanel

    if not p then
        return
    end

    local recipe =
        Safe(S.GetShoppingViewRecipe)
        or Safe(S.GetTrackedRecipe)

    if not p:IsVisible()
        or not recipe then

        if p.NCOrderProgress4 then

            p.NCOrderProgress4:Hide()

        end

        return

    end

    p.NCProgressHeight4 =
        p:GetHeight()

    p.NCProgressShift4 =
        Shift(p,30)

    p:SetHeight(
        p.NCProgressHeight4 + SHIFT
    )

    Strip(
        p,
        40,
        MarketReady(recipe.materials)
            and 3 or 2,
        false
    )

end

-- ================================================================
-- SMART ORDER SUMMARY
-- ================================================================

local banner
local serial

local function Money(value)

    if type(value) ~= "number" then
        return "Unknown"
    end

    local gold =
        math.floor(value/10000)

    local silver =
        math.floor(value/100)%100

    local copper =
        value%100

    if silver == 0 and copper == 0 then

        return gold .. " G"

    end

    return string.format(
        "%d G %02d S %02d C",
        gold,silver,copper
    )

end

-- ================================================================
-- NC_ORDER_SUMMARY_V3
-- ================================================================

local function ValidMoney(value)

    return type(value) == "number"
        and value == value
        and value >= 0
        and value < math.huge

end

local function SummaryText(parent, font, color)

    local t = parent:CreateFontString(
        nil,
        "OVERLAY",
        font or "GameFontNormal"
    )

    RGB(t, color or GOLD)

    return t

end

local function SummaryBackground(parent,r,g,b)

    local t = parent:CreateTexture(
        nil,
        "BACKGROUND"
    )

    t:SetColorTexture(r,g,b,1)

    return t

end

local function SummaryLine(parent)

    local t = parent:CreateTexture(
        nil,
        "ARTWORK"
    )

    t:SetHeight(1)

    t:SetColorTexture(
        0.40,0.33,0.10,1
    )

    return t

end

local function CenterAt(object,parent,y)

    object:ClearAllPoints()

    object:SetPoint(
        "TOP",parent,"TOP",0,-y
    )

end

local function LineAt(line,parent,y,inset)

    line:ClearAllPoints()

    line:SetPoint(
        "TOPLEFT",parent,"TOPLEFT",
        inset,-y
    )

    line:SetPoint(
        "TOPRIGHT",parent,"TOPRIGHT",
        -inset,-y
    )

end

local function BackgroundAt(
    texture,parent,y,height
)

    LineAt(texture,parent,y,14)

    texture:SetHeight(height)

end

local function CreateSummary()

    if banner then
        return
    end

    banner = CreateFrame(
        "Frame",
        "NewCraftOrderSummary4",
        UIParent,
        "BackdropTemplate"
    )

    banner:SetWidth(340)
    banner:SetFrameStrata("DIALOG")
    banner:SetClampedToScreen(true)

    banner:SetBackdrop({

        bgFile = WHITE,
        edgeFile = WHITE,
        edgeSize = 2

    })

    banner:SetBackdropColor(
        0.035,0.035,0.045,1
    )

    banner:SetBackdropBorderColor(
        GOLD[1],GOLD[2],GOLD[3],1
    )

    -- ============================================================
    -- HEADER
    -- ============================================================

    banner.logo = banner:CreateTexture(
        nil,
        "ARTWORK"
    )

    banner.logo:SetTexture(
        MEDIA .. "NCLogo.tga"
    )

    banner.logo:SetSize(28,28)

    banner.logo:SetPoint(
        "TOPLEFT",banner,"TOPLEFT",
        14,-9
    )

    banner.brand = SummaryText(
        banner,
        "GameFontNormalLarge",
        GOLD
    )

    banner.brand:SetPoint(
        "LEFT",banner.logo,"RIGHT",7,0
    )

    banner.brand:SetText("NewCraft+")

    -- Small close button.

    banner.close = CreateFrame(
        "Button",nil,banner
    )

    banner.close:SetSize(20,20)

    banner.close:SetPoint(
        "TOPRIGHT",banner,"TOPRIGHT",
        -8,-9
    )

    banner.close.Text = SummaryText(
        banner.close,
        "GameFontNormalLarge",
        GRAY
    )

    banner.close.Text:SetPoint("CENTER")
    banner.close.Text:SetText("x")

    banner.close:SetScript(
        "OnClick",
        function()
            banner:Hide()
        end
    )

    banner.close:SetScript(
        "OnEnter",
        function(self)
            RGB(self.Text,GOLD)
        end
    )

    banner.close:SetScript(
        "OnLeave",
        function(self)
            RGB(self.Text,GRAY)
        end
    )

    banner.headerLine = SummaryLine(banner)

    LineAt(
        banner.headerLine,banner,43,14
    )

    -- ============================================================
    -- ORDER INFORMATION
    -- ============================================================

    banner.title = SummaryText(
        banner,
        "GameFontNormalLarge",
        GREEN
    )

    CenterAt(
        banner.title,banner,53
    )

    banner.name = SummaryText(
        banner,
        "GameFontNormal",
        {0.64,0.21,0.93}
    )

    banner.name:SetWidth(310)

    if banner.name.SetWordWrap then
        banner.name:SetWordWrap(false)
    end

    CenterAt(
        banner.name,banner,77
    )

    banner.kind = SummaryText(
        banner,
        "GameFontNormalSmall",
        GRAY
    )

    CenterAt(
        banner.kind,banner,94
    )

    -- ============================================================
    -- PRICE SUMMARY
    -- ============================================================

    banner.priceBG = SummaryBackground(
        banner,
        0.12,0.10,0.045
    )

    banner.priceTitle = SummaryText(
        banner,
        "GameFontNormalSmall",
        GOLD
    )

    banner.priceTitle:SetText(
        "ORDER SUMMARY"
    )

    banner.rows = {}

    for i = 1,6 do

        local label = SummaryText(
            banner,
            "GameFontHighlightSmall",
            {0.90,0.90,0.90}
        )

        local value = SummaryText(
            banner,
            "GameFontNormalSmall",
            GOLD
        )

        label:SetJustifyH("LEFT")
        value:SetJustifyH("RIGHT")

        local strike = SummaryLine(banner)

        strike:SetPoint(
            "LEFT",value,"LEFT",0,0
        )

        strike:SetPoint(
            "RIGHT",value,"RIGHT",0,0
        )

        strike:SetColorTexture(
            0.55,0.55,0.55,1
        )

        strike:Hide()

        banner.rows[i] = {

            label = label,
            value = value,
            strike = strike

        }

    end

    banner.totalLine = SummaryLine(banner)

    -- ============================================================
    -- SAVINGS BOX
    -- ============================================================

    banner.savingsBG = SummaryBackground(
        banner,
        0.045,0.15,0.09
    )

    banner.savingsTitle = SummaryText(
        banner,
        "GameFontNormalSmall",
        GREEN
    )

    banner.savingsValue = SummaryText(
        banner,
        "GameFontNormalLarge",
        GREEN
    )

    local font, size, flags =
        banner.savingsValue:GetFont()

    if font then

        banner.savingsValue:SetFont(
            font,24,flags
        )

    end

    banner.savingsPercent = SummaryText(
        banner,
        "GameFontNormal",
        GREEN
    )

    -- ============================================================
    -- TIP APPRECIATION
    -- ============================================================

    banner.tipTitle = SummaryText(
        banner,
        "GameFontNormal",
        GOLD
    )

    banner.tipTitle:SetText(
        "|T" ..
        MEDIA ..
        "NCSummaryHeartV3.tga:14:14:0:0|t" ..
        " Thank you for your tip!"
    )

    banner.tipDescription = SummaryText(
        banner,
        "GameFontNormalSmall",
        GRAY
    )

    banner.tipDescription:SetText(
        "Crafted with care. Supported by you."
    )

    -- ============================================================
    -- FOOTER
    -- ============================================================

    banner.status = SummaryText(
        banner,
        "GameFontNormalSmall",
        GRAY
    )

    banner.footerLine = SummaryLine(banner)

    banner.footer = SummaryText(
        banner,
        "GameFontNormalSmall",
        GRAY
    )

    banner.footer:SetText(
        "NewCraft+ v" ..
        tostring(NC.Config.Version or "")
    )

    banner:Hide()

end

-- ================================================================
-- POSITION BESIDE MY ORDERS
-- ================================================================

local function PositionSummary()

    local root =
        _G.ProfessionsCustomerOrdersFrame

    local right =
        root and root:GetRight()

    local room =
        right
        and UIParent:GetWidth()
            - right * root:GetEffectiveScale()
            / UIParent:GetEffectiveScale()

    banner:ClearAllPoints()

    if root
        and root:IsVisible()
        and room
        and room >= banner:GetWidth()+12 then

        banner:SetPoint(
            "TOPLEFT",root,"TOPRIGHT",
            12,0
        )

    else

        banner:SetPoint(
            "TOPRIGHT",
            UIParent,
            "TOPRIGHT",
            -24,-120
        )

    end

end

-- ================================================================
-- SHOW CONFIRMED ORDER SUMMARY
-- ================================================================

function NC.ShowOrderSummary4(r)

    if type(r) ~= "table"
        or r.status ~= "Submitted" then

        return

    end

    CreateSummary()

    local preview =
        r.preview == true

    local actual = r.commission
    local base = r.ncSummaryBase
    local standard = r.standard
    local fee = r.ncSummaryFee

    local verified =
        ValidMoney(actual)
        and ValidMoney(base)
        and ValidMoney(standard)
        and standard > 0
        and base > 0

    local tip =
        verified
        and math.max(0,actual-base)
        or 0

    banner.title:SetText(

        preview
        and "SUMMARY PREVIEW"
        or "ORDER PLACED"

    )

    banner.name:SetText(
        r.name or "Crafting order"
    )

    banner.kind:SetText(
        r.kind
        or (r.recraft and "Recraft")
        or "New Craft"
    )

    Strip(
        banner,
        112,
        4,
        true
    )

    -- ============================================================
    -- PRICE DATA
    -- ============================================================

    local rows = {}

    local function Add(
        label,value,color,strike,total
    )

        rows[#rows+1] = {

            label = label,
            value = value,
            color = color or GOLD,
            strike = strike,
            total = total

        }

    end

    if verified then

        Add(
            "Standard price",
            Money(standard),
            GRAY,
            true
        )

        Add(
            "NewCraft+ price",
            Money(base),
            GOLD
        )

        if tip > 0 then

            Add(
                "Voluntary tip",
                Money(tip),
                GOLD
            )

        end

        Add(
            "Commission paid",
            Money(actual),
            GOLD
        )

    else

        Add(
            "Commission paid",
            Money(
                ValidMoney(actual)
                and actual
                or nil
            )
        )

    end

    if ValidMoney(fee) then

        Add(
            "Posting fee (quoted)",
            Money(fee),
            GRAY
        )

        Add(
            "Estimated total",
            Money(
                ValidMoney(actual)
                and actual+fee
                or nil
            ),
            GOLD,
            false,
            true
        )

    end

    -- ============================================================
    -- DYNAMIC PRICE BOX
    -- ============================================================

    local boxTop = 174

    banner.priceTitle:ClearAllPoints()

    banner.priceTitle:SetPoint(
        "TOPLEFT",
        banner,
        "TOPLEFT",
        24,-boxTop-9
    )

    local y = boxTop+31

    banner.totalLine:Hide()

    for i,pair in ipairs(banner.rows) do

        local row = rows[i]

        if row then

            if row.total then

                LineAt(
                    banner.totalLine,
                    banner,
                    y-5,
                    24
                )

                banner.totalLine:Show()

                y = y+5

            end

            pair.label:ClearAllPoints()
            pair.value:ClearAllPoints()

            pair.label:SetPoint(
                "TOPLEFT",
                banner,
                "TOPLEFT",
                24,-y
            )

            pair.value:SetPoint(
                "TOPRIGHT",
                banner,
                "TOPRIGHT",
                -24,-y
            )

            pair.label:SetText(row.label)
            pair.value:SetText(row.value)

            RGB(pair.value,row.color)

            RGB(
                pair.label,
                row.total
                and GOLD
                or {0.90,0.90,0.90}
            )

            pair.strike:SetShown(
                row.strike == true
            )

            pair.label:Show()
            pair.value:Show()

            y = y+20

        else

            pair.label:Hide()
            pair.value:Hide()
            pair.strike:Hide()

        end

    end

    BackgroundAt(
        banner.priceBG,
        banner,
        boxTop,
        y-boxTop+5
    )

    y = y+14

    -- ============================================================
    -- VERIFIED NEWCRAFT+ DISCOUNT
    -- ============================================================

    if verified then

        local difference =
            math.max(0, standard - base)

        local color = GREEN

        banner.savingsBG:SetColorTexture(
            0.045,
            0.15,
            0.09,
            1
        )

        BackgroundAt(
            banner.savingsBG,
            banner,
            y,
            78
        )

        banner.savingsTitle:SetText(
            "NEWCRAFT+ DISCOUNT"
        )

        banner.savingsValue:SetText(
            Money(difference)
        )

        local percent =
            difference / standard * 100

        banner.savingsPercent:SetText(
            string.format(
                "%s%.0f%%",
                difference > 0 and "-" or "",
                percent
            )
        )

        RGB(banner.savingsTitle,color)
        RGB(banner.savingsValue,color)
        RGB(banner.savingsPercent,color)

        CenterAt(
            banner.savingsTitle,banner,y+9
        )

        CenterAt(
            banner.savingsValue,banner,y+25
        )

        CenterAt(
            banner.savingsPercent,banner,y+56
        )

        banner.savingsBG:Show()
        banner.savingsTitle:Show()
        banner.savingsValue:Show()
        banner.savingsPercent:Show()

        y = y+90

    else

        banner.savingsBG:Hide()
        banner.savingsTitle:Hide()
        banner.savingsValue:Hide()
        banner.savingsPercent:Hide()

    end

    -- ============================================================
    -- OPTIONAL THANK YOU
    -- ============================================================

    if tip > 0 then

        CenterAt(
            banner.tipTitle,
            banner,
            y+3
        )

        CenterAt(
            banner.tipDescription,
            banner,
            y+21
        )

        banner.tipTitle:Show()
        banner.tipDescription:Show()

        y = y+43

    else

        banner.tipTitle:Hide()
        banner.tipDescription:Hide()

    end

    -- ============================================================
    -- FINAL STATUS
    -- ============================================================

    banner.status:SetText(

        preview
        and "Preview only - no order placed."
        or "Awaiting crafter completion."

    )

    CenterAt(
        banner.status,banner,y+2
    )

    LineAt(
        banner.footerLine,
        banner,
        y+21,
        14
    )

    CenterAt(
        banner.footer,banner,y+29
    )

    banner:SetHeight(y+47)

    PositionSummary()

    banner:Show()

    -- Do not suppress live notifications during previews.

    if not preview then

        NC.LastOrderSummaryAt4 =
            verified and GetTime() or nil

    end

    serial = (serial or 0)+1

    local token = serial

    -- Show for 15 seconds.

    C_Timer.After(15,function()

        if token == serial then

            banner:Hide()

        end

    end)

end

-- ================================================================
-- SAFE SUMMARY PREVIEW
-- No order submission or database changes.
-- ================================================================

SLASH_NEWCRAFTSUMMARYV21 =
    "/ncsummarytest"

SlashCmdList.NEWCRAFTSUMMARYV2 = function(msg)

    local mode =
        tostring(msg):lower():match("^%s*(.-)%s*$")

    local previewCommission = 5000000

    if mode == "tip" then

        previewCommission = 6000000

    elseif mode == "generous" then

        previewCommission = 15000000

    end

    NC.ShowOrderSummary4({

        preview = true,

        status = "Submitted",

        name = "Adherent's Silken Shroud",

        kind = "Recraft",

        recraft = true,

        standard = 10000000,

        ncSummaryBase = 5000000,

        commission = previewCommission,

        ncSummaryFee = 50000

    })

end

-- ================================================================
-- NC_RC3_AH_SNAPSHOT
-- ================================================================

local refreshWithProgress = AH.Refresh

AH.Refresh = function(...)

    return S.WithInventorySnapshot(
        refreshWithProgress,
        ...
    )

end
