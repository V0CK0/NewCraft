local _, NC = ...

local function CreateButton()

    if _G.NewCraftControlMinimapButton
        or not Minimap then
        return
    end

    local b = CreateFrame(
        "Button",
        "NewCraftControlMinimapButton",
        Minimap,
        "BackdropTemplate"
    )

    b:SetSize(34, 34)
    b:SetFrameStrata("HIGH")

    b:SetPoint(
        "BOTTOMLEFT",
        Minimap,
        "BOTTOMLEFT",
        -4,
        -4
    )

    local icon = b:CreateTexture(nil, "ARTWORK")

    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)

    icon:SetTexture(136241)

    b:RegisterForClicks("LeftButtonUp")

    b:SetScript("OnClick", function()

        if NC.CustomerDashboard
            and NC.CustomerDashboard.Toggle then

            NC.CustomerDashboard.Toggle()

        end

    end)

    b:SetScript("OnEnter", function(self)

        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("NewCraft+", 1, 0.82, 0)

        GameTooltip:AddLine(
            "Left-click: Open Customer Dashboard",
            1, 1, 1
        )

        GameTooltip:Show()

    end)

    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local db = NewCraftOrderPlusDB
    local cc = db and db.controlCenter

    b:SetShown(not cc or cc.showMinimap ~= false)

end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", CreateButton)