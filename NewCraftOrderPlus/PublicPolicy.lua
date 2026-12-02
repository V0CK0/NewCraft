local _, NC = ...

if NC.IsPrivateEdition == true then
    return
end

NC.IsDeveloperMode = function()
    return false
end

NC.SetDeveloperMode = function()
    return false
end

if NC.VisualIdentity then

    NC.VisualIdentity.IsCrafter = function()
        return false
    end

end

if NC.Notifications then

    NC.Notifications.Open = function()
        return
    end

    NC.Notifications.SendCompletion = function()
        return false
    end

end

local privateCommands = {

    "NEWCRAFTCATALOGDEBUG",
    "NEWCRAFTADMIN",
    "NEWCRAFTNOTIFY",
    "NEWCRAFTROUTETEST164",
    "NEWCRAFTCOMPLETION173",
    "NEWCRAFTCOMPLETIONPREVIEW",
    "NEWCRAFTTRACKER175",
    "NEWCRAFTPRIVATEEARNINGS130",
    "NEWCRAFTCUSTOMERS150",
    "NEWCRAFTSUMMARYV2",
    "NEWCRAFTTIPTEST112",
    "NEWCRAFTNATIVEMONITOR",
    "NEWCRAFTORDERCOUNTER",
    "NEWCRAFTDELIVERY",
    "NEWCRAFTMAILSTATUS",
    "NEWCRAFTUNIVERSALUI",
    "NEWCRAFTPALETTE",
    "NEWCRAFTSTYLE",
    "NEWCRAFTPOLISH161",
    "NCSILENTCOMMUNICATION"

}

local function RemoveCommand(key)

    SlashCmdList[key] = nil

    for i = 1, 20 do
        _G["SLASH_" .. key .. i] = nil
    end

end

local function CleanCommands()

    for _, key in ipairs(privateCommands) do
        RemoveCommand(key)
    end

end

CleanCommands()

local function Guard(key, blocked)

    local original = SlashCmdList[key]

    if type(original) ~= "function" then
        return
    end

    SlashCmdList[key] = function(message, ...)

        local cmd = tostring(message or "")
            :lower()
            :match("^%s*(%S*)")

        if blocked[cmd] then
            return
        end

        return original(message, ...)

    end

end

Guard("NEWCRAFTORDERPLUS", {

    test = true,
    quality = true,
    clear = true,
    admin = true,
    notifications = true,
    recipeexport = true,
    recipescan = true,
    debug = true

})

Guard("NEWCRAFTORDERHISTORY", {

    test = true,
    legacy = true,
    status = true

})

Guard("NEWCRAFTSHOPPING", {

    debug = true,
    test = true

})

Guard("NEWCRAFTSTATUS", {

    online = true,
    offline = true,
    busy = true,
    away = true,
    dungeon = true,
    disable = true,
    contact = true

})

Guard("NEWCRAFTPATCHNOTES", {

    preview = true

})

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")

f:SetScript("OnEvent", function()

    CleanCommands()

end)