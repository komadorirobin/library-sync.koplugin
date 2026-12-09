-- KOReader owns the sidecar location, serialization and original book properties.
-- Keep the last values we wrote next to the overrides. This works even for
-- books with no Library Sync manifest entry, and follows a moved sidecar.
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("gettext")
local Metadata = {}

local function text(value)
    if type(value) ~= "string" and type(value) ~= "number" then return end
    local s = tostring(value):match("^%s*(.-)%s*$")
    if s ~= "" then return s end
end

local function lines(values)
    local result, seen = {}, {}
    for _, value in ipairs(values or {}) do
        local s = text(value)
        if s and not seen[s] then
            result[#result + 1] = s
            seen[s] = true
        end
    end
    if #result > 0 then return table.concat(result, "\n") end
end

local function write(plugin, path, book)
    if not plugin.write_koreader_metadata then return "skipped" end
    if plugin:isCurrentDocumentPath(path) then return "skipped_open" end
    local attr = require("libs/libkoreader-lfs").attributes(path)
    if not attr or attr.mode ~= "file" then return "failed", _("Book file is missing.") end

    local DocSettings = require("docsettings")
    local existing = DocSettings:findCustomMetadataFile(path)
    local settings = DocSettings.openSettingsFile(existing)
    local props = settings:readSetting("custom_props")
    local previous = settings:readSetting("library_sync_props")
    -- KOReader returns an empty settings object on parse errors. Never
    -- replace an unreadable sidecar with an apparently fresh one.
    if (existing and type(props) ~= "table")
        or (previous ~= nil and type(previous) ~= "table") then
        return "failed", _("Cannot read existing custom metadata.")
    end
    props, previous = props or {}, previous or {}
    local incoming = {
        title = text(book.title),
        authors = lines(book.authors) or text(book.author),
        series = text(book.series),
        series_index = text(book.series_index),
        language = text(book.language),
        keywords = plugin.write_koreader_keywords and lines(book.metadata_categories) or nil,
    }

    -- Never assign the server's volume number to a different local series.
    if props.series ~= previous.series and props.series ~= incoming.series then
        incoming.series_index = nil
    end
    local changed = false
    for key, value in pairs(incoming) do
        -- A pre-existing edit, including an explicitly cleared value, wins.
        -- Never claim a manual field just because it matches the server.
        if props[key] == previous[key] and props[key] ~= value then
            props[key], previous[key] = value, value
            changed = true
        end
    end
    if not changed then return "skipped" end

    if not existing then
        -- Book information -> Reset needs the original values, including
        -- fields the server does not supply (notably the full description).
        local info = plugin.ui and plugin.ui.bookinfo
        local original = info and info:getDocProps(path)
        if type(original) ~= "table" then return "failed", _("Cannot read original book information.") end
        local snapshot = {}
        for k, v in pairs(original) do
            if k ~= "display_title" then snapshot[k] = v end
        end
        settings:saveSetting("doc_props", snapshot)
    end
    settings:saveSetting("custom_props", props)
    settings:saveSetting("library_sync_props", previous)
    if not settings:flushCustomMetadata(path) then
        return "failed", _("Cannot save KOReader custom metadata.")
    end
    return "refreshed"
end

local function broadcast(name, path)
    local ok, err = pcall(function()
        UIManager:broadcastEvent(require("ui/event"):new(name, path))
    end)
    if not ok then logger.warn("[LibrarySync] Metadata notification failed:", name, err) end
end

function Metadata.newResult(skipped)
    return { refreshed = 0, skipped = skipped or 0, skipped_open = 0, failed = 0, remaining = 0 }
end

function Metadata.apply(plugin, path, book, result)
    local ok, status, err = pcall(write, plugin, path, book)
    if not ok then
        logger.warn("[LibrarySync] Custom metadata error:", path, status)
        status, err = "failed", _("Cannot update KOReader custom metadata.")
    end
    result[status] = result[status] + 1
    if status == "refreshed" then broadcast("InvalidateMetadataCache", path) end
    if err then result.last_error = err end
end

function Metadata.notify(result)
    if result.refreshed > 0 then
        broadcast("BookMetadataChanged")
    end
end

function Metadata.runBlocking(plugin, queue, skipped)
    local result = Metadata.newResult(skipped)
    for _, item in ipairs(queue) do
        if plugin.abort_sync then break end
        Metadata.apply(plugin, item.local_path, item.remote, result)
    end
    Metadata.notify(result)
    return result
end

-- Yield between small batches, including when all server signatures match.
-- Only invalidate the complete shelf once, after the last batch or cancel.
function Metadata.run(plugin, queue, skipped, done, silent)
    local result = Metadata.newResult(skipped)
    local i, total = 0, #queue
    local function step()
        if not silent and not plugin.abort_sync and i < total and i % 40 == 0 then
            plugin:showProgressDialog(string.format(
                _("Updating KOReader metadata…\n\nChecked: %d of %d\nUpdated: %d\nFailed: %d"),
                i, total, result.refreshed, result.failed))
        end
        local limit = math.min(i + 8, total)
        while i < limit and not plugin.abort_sync do
            i = i + 1
            local item = queue[i]
            Metadata.apply(plugin, item.local_path, item.remote, result)
        end
        if i < total and not plugin.abort_sync then
            UIManager:scheduleIn(0.01, step)
        else
            result.remaining = total - i
            Metadata.notify(result)
            done(not plugin.abort_sync, result)
        end
    end
    step()
end

return Metadata
