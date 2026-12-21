-- Load the editor only when the user opens the naming menu.
local Naming = require("library_sync_naming")
local T = Naming.text
local UIManager = require("ui/uimanager")
local InputDialog = require("ui/widget/inputdialog")
local InfoMessage = require("ui/widget/infomessage")
local M = {}

local samples = {
    { title = "Dawn", author = "Ada West", series = "Atlas", series_index = "2.0", file_extension = "cbz" },
    { title = "Spring", author = "Sam Wood", file_extension = "epub" },
}

local function preview(owner, template, digits, example)
    local draft = setmetatable({
        filename_profile = "template", filename_template = template, filename_digits = digits,
    }, { __index = owner })
    local ok, text = pcall(draft.preferredDownloadFilename, draft, samples[example])
    return tostring(text), ok
end

local function persist(owner, profile, template, digits)
    local old_profile, old_template, old_digits = owner.filename_profile, owner.filename_template, owner.filename_digits
    owner.filename_profile, owner.filename_template, owner.filename_digits = profile, template, digits
    if owner:saveSettings() then return true end
    owner.filename_profile, owner.filename_template, owner.filename_digits = old_profile, old_template, old_digits
    UIManager:show(InfoMessage:new{ text = T("Could not save filename settings.", "Kunde inte spara filnamnsinställningarna.") })
    return false
end

local function digitLabel(width)
    return string.format(T("Series number (%s)", "Serienummer (%s)"), string.format("%0" .. width .. "d", 1))
end

function M.edit(owner)
    local dialog
    local digits = Naming.width(owner.filename_digits)
    local example = 1
    local template = owner.filename_template or Naming.default_template
    local function update()
        if not dialog or not dialog._input_widget then return end
        local button = dialog.button_table:getButtonById("preview")
        local text = preview(owner, dialog:getInputText(), digits, example)
        if button.text ~= text then
            button:setText(text, button.width)
            UIManager:setDirty(dialog, "ui", button.dimen)
        end
    end
    local function field(label, token)
        return { text = label, callback = function() dialog:addTextToInput(token) end }
    end
    local function save()
        local value = dialog:getInputText()
        local err, ok = preview(owner, value, digits, 1)
        if not ok then
            UIManager:show(InfoMessage:new{ text = err })
            return
        end
        if persist(owner, "template", value, digits) then UIManager:close(dialog) end
    end
    dialog = InputDialog:new{
        title = T("Filename template", "Filnamnsmall"),
        description = T("Tap the preview to switch examples.", "Tryck på filnamnet för att byta exempel."),
        input = template,
        input_type = "text",
        allow_newline = false,
        edited_callback = update,
        buttons = {
            {
                { id = "preview", text = preview(owner, template, digits, example),
                  callback = function() example = 3 - example; update() end },
            },
            {
                field(T("Title", "Titel"), "{title}"),
                field(T("Author", "Författare"), "{author}"),
                field(T("Surname first", "Efternamn först"), "{author_sort}"),
            },
            {
                field(T("Series", "Serie"), "{series}"),
                field(T("Number", "Nummer"), "{series_index}"),
                field(" - ", " - "),
            },
            {
                { id = "digits", text = digitLabel(digits), callback = function()
                    digits = digits % 4 + 1
                    local button = dialog.button_table:getButtonById("digits")
                    button:setText(digitLabel(digits), button.width)
                    UIManager:setDirty(dialog, "ui", button.dimen)
                    update()
                end },
            },
            {
                { text = T("Cancel", "Avbryt"), callback = function() UIManager:close(dialog) end },
                { text = T("Save and use", "Spara och använd"), is_enter_default = true, callback = save },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function M.menu(owner, profiles)
    local items = {}
    for _, profile in ipairs(profiles) do
        local id = profile.id
        local item = {
            text = profile.label,
            checked_func = function() return (owner.filename_profile or "sync_default") == id end,
        }
        if id == "template" then
            item.callback = function(menu)
                owner:runAfterMenuClose(menu, function() M.edit(owner) end)
            end
        else
            item.keep_menu_open = true
            item.callback = function()
                if not persist(owner, id, owner.filename_template, owner.filename_digits) then return end
                if Naming.templates[id] then
                    UIManager:show(InfoMessage:new{
                        text = preview(owner, Naming.templates[id], owner.filename_digits, id == "standalone" and 2 or 1),
                        timeout = 2,
                    })
                end
            end
        end
        items[#items + 1] = item
    end
    items[#items].separator = true
    local choices = {}
    for width = 1, 4 do
        choices[width] = {
            text = string.format("%0" .. width .. "d", 1),
            checked_func = function() return Naming.width(owner.filename_digits) == width end,
            callback = function()
                persist(owner, owner.filename_profile, owner.filename_template, width)
            end,
        }
    end
    items[#items + 1] = {
        text_func = function() return digitLabel(Naming.width(owner.filename_digits)) end,
        sub_item_table = choices,
    }
    items[#items + 1] = {
        text = T("Custom rules file path", "Sökväg till egen regelfil"),
        callback = function(menu)
            owner:runAfterMenuClose(menu, function() owner:showPathRulesFileConfig() end)
        end,
    }
    return items
end

return M
