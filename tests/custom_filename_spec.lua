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

os.remove(rules_path)
print("Custom filename rules: all cases passed")
