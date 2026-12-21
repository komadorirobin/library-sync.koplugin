package.path = "./?.lua;./?/init.lua;" .. package.path

package.preload["ui/uimanager"] = function() return {} end
package.preload["ui/widget/infomessage"] = function() return {} end
package.preload["ui/widget/confirmbox"] = function() return {} end
package.preload["ui/widget/inputdialog"] = function() return {} end
package.preload["ui/widget/buttondialog"] = function() return {} end
package.preload["ui/widget/container/widgetcontainer"] = function()
    return { new = function(_, value) return value end }
end
package.preload["logger"] = function()
    return { info = function() end, warn = function() end, err = function() end }
end
package.preload["gettext"] = function() return function(value) return value end end
package.preload["dump"] = function() return function() return "{}" end end
package.preload["grimmory_updater"] = function() return {} end
package.preload["util"] = function() return { partialMD5 = function() return "x" end } end

package.preload["libs/libkoreader-lfs"] = function()
    return {
        attributes = function() return nil end,
        mkdir = function() return true end,
        dir = function() return function() return nil end end,
    }
end

local plugin = dofile("main.lua")

local rules_path = os.tmpname()
local function writeRules(source)
    local file = assert(io.open(rules_path, "wb"))
    file:write(source)
    file:close()
end

plugin.filename_profile = "custom_rules"
plugin.routing_profile = "flat"
plugin.path_rules_file = rules_path

local series_book = {
    title = "The Fellowship", author = "J. R. R. Tolkien", series = "Lord of the Rings",
    series_index = "2", file_extension = "epub",
}
local standalone = { title = "Dune", author = "Frank Herbert", file_extension = "epub" }

-- Profile is selectable and persisted-value validated.
local found = false
for _, profile in ipairs({ "custom_rules" }) do
    local menu = plugin:getFilenameProfileMenu()
    for _, item in ipairs(menu) do
        if item.text == "Custom rules file" then found = true end
    end
end
assert(found, "custom filename profile missing from menu")

-- padSeriesIndex
assert(plugin:padSeriesIndex("2", 2) == "02")
assert(plugin:padSeriesIndex("2.5", 2) == "02.5")
assert(plugin:padSeriesIndex("10", 2) == "10")
assert(plugin:padSeriesIndex("", 2) == "")
assert(plugin:padSeriesIndex(nil, 2) == "")
assert(plugin:padSeriesIndex("1a", 2) == "1a")
assert(plugin:padSeriesIndex("7", 3) == "007")
assert(plugin:padSeriesIndex("1.0", 2) == "01")
assert(plugin:padSeriesIndex("2.50", 2) == "02.5")
assert(plugin:padSeriesIndex("10.0", 2) == "10")
assert(plugin:padSeriesIndex("2.", 2) == "02")
assert(plugin:padSeriesIndex("0.5", 2) == "00.5")
assert(plugin:padSeriesIndex("0", 2) == "00")

-- "NN. Title - Author" with a Calibre-style whole-number index "1.0".
writeRules([[
return {
    filename = function(book, h)
        local idx  = h.pad(book.series_index, 2)
        local rest = h.join_nonempty(" - ", book.title, book.author)
        return idx ~= "" and (idx .. ". " .. rest) or rest
    end,
}]])
assert(plugin:preferredDownloadFilename({ title = "His Majesty's Dragon", author = "Naomi Novik",
    series_index = "1.0", file_extension = "epub" }) == "01. His Majesty's Dragon - Naomi Novik.epub")

-- Template string.
writeRules('return { filename = "{series_index} - {title} - {author}" }')
assert(plugin:preferredDownloadFilename(series_book) == "2 - The Fellowship - J. R. R. Tolkien.epub")

-- Unsafe characters and path separators are sanitized.
writeRules('return { filename = "{title}" }')
assert(plugin:preferredDownloadFilename({ title = "A/B: C?", author = "x" }) == "A-B C.epub")

-- Function form with padding and optional parts; extension follows the book.
writeRules([[
return {
    filename = function(book, h)
        return h.join_nonempty(" - ", h.pad(book.series_index, 2), book.title, book.author)
    end,
}]])
assert(plugin:preferredDownloadFilename(series_book) == "02 - The Fellowship - J. R. R. Tolkien.epub")
assert(plugin:preferredDownloadFilename(standalone) == "Dune - Frank Herbert.epub")
local cbz = { title = "Vol", author = "A", file_extension = "cbz" }
assert(plugin:preferredDownloadFilename(cbz) == "Vol - A.cbz")

-- Per-rule filename: first matching rule that defines `filename` wins.
writeRules([[
return {
    rules = {
        { path = "Ignored" },
        { when = function(book) return book.series ~= nil end,
          filename = function(book, h) return h.pad(book.series_index, 2) .. " - " .. book.title end },
    },
    filename = "{title}",
}]])
assert(plugin:preferredDownloadFilename(series_book) == "02 - The Fellowship.epub")
assert(plugin:preferredDownloadFilename(standalone) == "Dune.epub")

-- Filename works with a non-custom folder profile.
assert(plugin:preferredDownloadRelativePath(series_book) == "02 - The Fellowship.epub")

-- Failures never fall back: they raise with an explanation.
local function failsWith(book, fragment)
    local ok, err = pcall(plugin.preferredDownloadFilename, plugin, book)
    assert(not ok, "expected failure")
    assert(tostring(err):find(fragment, 1, true), tostring(err))
end
writeRules('return { rules = {} }')
failsWith(standalone, "defines no 'filename'")
writeRules('return { filename = function() error("boom") end }')
failsWith(standalone, "boom")
writeRules('return { filename = function() return "" end }')
failsWith(standalone, "empty file name")
writeRules('return { filename = function() return 5 end }')
failsWith(standalone, "did not return text")
writeRules('return { filename = 5 }')
failsWith(standalone, "template string or a function")
writeRules('return { filename = "{series}" }')
failsWith(standalone, "empty file name")
writeRules('this is not lua')
failsWith(standalone, "Could not load")
writeRules('return function() return "x" end')
failsWith(standalone, "must return a table")
os.remove(rules_path)
failsWith(standalone, "Could not load")

-- Preflight stops the whole run and names the book.
writeRules('return { filename = "{series}" }')
local ok, message = plugin:validateDownloadRoutingMetadata({ series_book, standalone }, nil)
assert(ok == false and message:find("Dune", 1, true) and message:find("No books were downloaded", 1, true), tostring(message))
writeRules('return { filename = "{title}" }')
assert(plugin:validateDownloadRoutingMetadata({ series_book, standalone }, nil) == true)

-- downloadBook reports the error instead of throwing.
writeRules('return { rules = {} }')
plugin.local_path = "/library"
local downloaded, path, err = plugin:downloadBook(standalone)
assert(downloaded == false and path == nil and tostring(err):find("defines no 'filename'", 1, true), tostring(err))

-- Custom name is among the duplicate-detection candidates; errors do not break matching.
writeRules('return { filename = "{series_index} - {title}" }')
local names = plugin:generatePossibleFilenames(series_book)
local has = false
for _, name in ipairs(names) do if name == "2 - The Fellowship.epub" then has = true end end
assert(has, "custom name missing from candidates")
writeRules('return { rules = {} }')
assert(#plugin:generatePossibleFilenames(series_book) > 0)

-- Other profiles are unaffected.
plugin.filename_profile = "calibre_title_authors"
assert(plugin:preferredDownloadFilename(standalone) == "Dune - Frank Herbert.epub")

-- Preview and the OPDS renderer must agree. Empty parts drop their separator.
local Naming = require("library_sync_naming")
local volume = { title = "Dawn", author = "Ada West", series = "Atlas", series_index = "2.50", file_extension = "cbz" }
plugin.filename_profile = "manga"
assert(plugin:preferredDownloadFilename(volume) == "Atlas - 02.5 - Dawn.cbz")
assert(plugin:preferredDownloadFilename(standalone) == "Dune.epub")
plugin.filename_profile, plugin.filename_digits = "book_series", 4
assert(plugin:preferredDownloadFilename(volume) == "Atlas - 0002.5 - Dawn - Ada West.cbz")
plugin.filename_profile = "standalone"
assert(plugin:preferredDownloadFilename(standalone) == "Dune - Herbert, Frank.epub")
assert(plugin:preferredDownloadFilename({ title = "Dune" }) == "Dune.epub")
plugin.filename_profile, plugin.filename_template = "template", "{series_index} - {title}"
assert(plugin:preferredDownloadFilename(volume) == "0002.5 - Dawn.cbz")
assert(plugin:preferredDownloadFilename({ title = "A - B/C?" }) == "A - B-C.epub")
assert(plugin:padSeriesIndex("12345") == "12345")
assert(plugin:padSeriesIndex("2.50") == "0002.5")
assert(Naming.width("999") == 2 and Naming.width(2.5) == 2)
for _, value in ipairs({ "", "{author", "{typo}", "{title}\n", "{{title}}", "literal" }) do
    assert(not Naming.validate(value), value)
end
plugin.filename_template = "{title}"
failsWith({ title = "..." }, "empty file name")
failsWith({ title = ".hidden" }, "empty file name")
failsWith({ title = string.rep("a", 256) }, "bytes")

-- The real menu callbacks update a draft. Only Save commits the draft.
local UI, InputDialog, Info = require("ui/uimanager"), require("ui/widget/inputdialog"), require("ui/widget/infomessage")
local dialog, saves, notice = nil, 0, nil
function UI:show(widget)
    if widget.buttons then dialog = widget else notice = widget.text end
end
function UI:close(widget) if widget == dialog then dialog = nil end end
function UI:scheduleIn(_, fn) fn() end
function UI:setDirty() end
function Info:new(options) return options end
function InputDialog:new(options)
    local ids = {}
    for _, row in ipairs(options.buttons) do
        for _, button in ipairs(row) do
            if button.id then ids[button.id] = button end
            function button:setText(value) self.text = value end
        end
    end
    options._input_widget = {}
    options.button_table = { getButtonById = function(_, id) return ids[id] end }
    function options:getInputText() return self.input end
    function options:addTextToInput(value) self.input = self.input .. value; self.edited_callback() end
    function options:onShowKeyboard() end
    return options
end
function plugin:saveSettings() saves = saves + 1; return true end
local menu = {}
for _, item in ipairs(plugin:getFilenameProfileMenu()) do
    menu[item.text or item.text_func()] = item
end
local manga, editor, numbers = menu.Manga, menu["Edit filename template…"], menu["Series number (0001)"]
manga.callback()
assert(manga.checked_func() and notice == "Atlas - 0002 - Dawn.cbz")
numbers.sub_item_table[2].callback()
assert(numbers.sub_item_table[2].checked_func() and plugin.filename_digits == 2)
editor.callback()
local rows = dialog.buttons
assert(rows[1][1].text == "Dawn.cbz")
rows[3][3].callback()
rows[3][2].callback()
rows[4][1].callback()
assert(rows[1][1].text == "Dawn - 002.cbz")
rows[1][1].callback()
assert(rows[1][1].text == "Spring.epub")
rows[5][1].callback()
assert(not dialog and saves == 2 and plugin.filename_digits == 2 and plugin.filename_template == "{title}")
editor.callback()
dialog.input = "{typo}"
dialog.buttons[5][2].callback()
assert(notice:match("typo") and dialog and saves == 2)
dialog.input = "{title} - {series_index}"
dialog.buttons[5][2].callback()
assert(not dialog and editor.checked_func() and saves == 3 and plugin:preferredDownloadFilename(volume) == "Dawn - 02.5.cbz")

editor.callback()
dialog.input = "{title}"
local save_settings = plugin.saveSettings
plugin.saveSettings = function() return false end
dialog.buttons[5][2].callback()
assert(dialog and notice:find("Could not save") and plugin.filename_template == "{title} - {series_index}")
dialog.buttons[5][1].callback()
plugin.saveSettings = save_settings

-- Different folders can both contain "01.cbz". Never treat a generic
-- basename in a different folder as a duplicate or authorize a sidecar write.
plugin.server_type, plugin.server_url = "bookorbit", "https://example.invalid"
plugin.username, plugin.password = "", ""
local manifest = { books = {} }
function plugin:loadManifest() return manifest end
function plugin:usesKOReaderSidecars() return true end
local a = { book_id = "1", book_file_id = "11", title = "Alpha", series = "A", series_index = "1.0", file_extension = "cbz" }
local b = { book_id = "2", book_file_id = "21", title = "Beta", series = "B", series_index = "1.0", file_extension = "cbz" }
plugin.filename_profile = "custom_rules"
writeRules([[return { rules = {
    {filename = function(b, h) return h.pad(b.series_index) end},
    {path = "{series}"},
} }]])
local missing, conflict = plugin:buildMissingBookQueue({}, {a, b})
assert(not missing and conflict:find("01.cbz", 1, true) and conflict:find("Alpha") and conflict:find("Beta"))
plugin.routing_profile = "custom"
local local_a = { filename = "A/01.cbz", path = "/library/A/01.cbz" }
local queue, _, sidecars, plan = plugin:buildMissingBookQueue({local_a}, {b})
assert(#queue == 1 and queue[1] == b and #sidecars == 0 and plan.paths[b] == "B/01.cbz")
missing, conflict = plugin:buildMissingBookQueue({local_a}, {a})
assert(not missing and conflict:find("A/01.cbz", 1, true))
assert(#plugin:buildMetadataRefreshQueue({local_a}, {a}) == 0)
local repeated = {}
for k, v in pairs(a) do repeated[k] = v end
assert(#plugin:buildMissingBookQueue({}, {a, repeated}) == 1)
plugin:storeManifestEntry(manifest, local_a.path, a)
repeated.book_file_id = "12"
assert(not plugin:buildMissingBookQueue({local_a}, {repeated}))
assert(#plugin:buildMetadataRefreshQueue({local_a}, {repeated}) == 0)
queue, _, sidecars = plugin:buildMissingBookQueue({local_a}, {a, b})
assert(#queue == 1 and queue[1] == b and #sidecars == 1 and sidecars[1].remote == a)
b.series = "A"
assert(not plugin:buildMissingBookQueue({local_a}, {b}))
b.series = "B"
a.series = "Renamed"
assert(#plugin:buildMissingBookQueue({local_a}, {a}) == 0)
a.series = "A"
plugin.server_url = "https://other.invalid"
assert(not plugin:buildMissingBookQueue({local_a}, {a}))
plugin.server_url = "https://example.invalid"
plugin.routing_profile = "flat"
writeRules('return {filename = "{title}"}')
assert(not plugin:validateCustomFilenames({{title="Same?"}, {title="same"}}))
assert(plugin:validateCustomFilenames({{title="Same", file_extension="cbz"}, {title="Same", file_extension="epub"}}))
writeRules('return {filename = "{titel} - {author}"}')
failsWith(standalone, "titel")

writeRules('return { rules = "bad", filename = "{title}" }')
assert(not plugin:validateCustomFilenames({standalone}))

-- A single rule snapshot covers preflight, lookup and all actual destinations.
-- The filesystem and transport below are in memory. Never touch a real library.
local files, calls, reads = {}, 0, 0
local lfs = require("libs/libkoreader-lfs")
function lfs.attributes(path) if files[path] then return { size = #files[path], mode = "file" } end end
function plugin:buildServerUrl(url) return url end
function plugin:usesKOReaderSidecars() return false end
function plugin:queueBookOrbitRegistration() end
local inject
function plugin:downloadToTemporaryFile(url, headers, path)
    calls = calls + 1
    files[path] = url
    if inject then files[inject] = "someone else's file" end
    return true, nil, 200, {}
end
local old_remove, old_rename, real_dofile = os.remove, os.rename, dofile
os.remove = function(path) files[path] = nil; return true end
os.rename = function(src, dest) files[dest], files[src] = files[src], nil; return true end
dofile = function(path)
    if path == rules_path then reads = reads + 1 end
    return real_dofile(path)
end
plugin.routing_profile = "custom"
writeRules('return { filename = "{title}", fallback = "Test" }')
local many = {}
for i = 1, 1000 do many[i] = {book_id=i+100, title="Test "..i, download_url="Book "..i} end
ok, message, plan = plugin:validateDownloadRoutingMetadata(many)
assert(ok and plan, message)
queue = assert(plugin:buildMissingBookQueue({}, many, plan))
assert(#queue == #many and reads == 1)
writeRules('return { filename = "New - {title}", fallback = "Other" }')
for i, book in ipairs(queue) do
    local done, destination, why = plugin:downloadBook(book, nil, { plan = plan, record_history = false })
    assert(done and destination == "/library/Test/Test "..i..".epub" and files[destination] == book.download_url, why)
end
assert(calls == 1000 and reads == 1)
assert(not plugin:downloadBook(queue[1], nil, { plan = plan, record_history = false }) and calls == 1000)
ok, message, plan = plugin:validateDownloadRoutingMetadata(many)
assert(ok and reads == 2 and plan.paths[many[1]] == "Other/New - Test 1.epub")
inject = "/library/" .. plan.paths[many[1]]
assert(not plugin:downloadBook(many[1], nil, { plan = plan, record_history = false }))
assert(calls == 1001 and files[inject] == "someone else's file" and not files[inject .. ".grimmorytmp"])
-- The UI's asynchronous download loop must pass the same snapshot along.
function plugin:showProgressDialog() end
function plugin:saveManifest() end
function plugin:recordDownload() end
function plugin:flushBookOrbitRegistrationQueue() return true, {} end
local finished
inject = nil
plugin:downloadMissingBooksAsync({many[2], many[3]}, manifest, function(success, result)
    assert(success and result.downloaded == 2 and result.failed == 0)
    finished = true
end, nil, plan)
assert(finished and reads == 2 and calls == 1003 and files["/library/Other/New - Test 2.epub"] == "Book 2")
os.remove, os.rename, dofile = old_remove, old_rename, real_dofile

os.remove(rules_path)
print("Custom filename rules: all cases passed")
