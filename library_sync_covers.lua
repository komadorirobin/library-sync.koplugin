-- Only loaded when cover sync is enabled. Keep ownership next to the image,
-- independent of the book, reading progress, text overrides and sync manifest.
local DocSettings = require("docsettings")
local sha256 = require("ffi/sha2").sha256
local util = require("util")
local _ = require("gettext")
local Covers = {}
local MAX_BYTES = 12 * 1024 * 1024
local MARKER = "/.library-sync-cover"

local function read(path, limit)
    local f = io.open(path, "rb")
    if not f then return end
    local size = f:seek("end")
    local data
    if size and size > 0 and size <= limit and f:seek("set") then data = f:read(size) end
    f:close()
    if data and #data == size then return data end
end

local function safeETag(tag)
    if type(tag) == "string" and #tag <= 256 and not tag:find("%c") then return tag end
    return ""
end

-- This is plain data, never a Lua file. URLs can contain access tokens.
local function owner(file)
    local dir = file:match("^(.*)/[^/]+$")
    local saved = read(dir .. MARKER, 512)
    if not saved then return end
    local digest, source, quality, etag = saved:match("^(%x+)\n(%x+)\n(%a+)\n(.*)$")
    if not digest or (quality ~= "api" and quality ~= "opds") then return end
    return { dir = dir, digest = digest, source = source, quality = quality, etag = safeETag(etag), saved = saved }
end

local function imageExtension(data)
    if data:sub(1, 3) == "\255\216\255" then return "jpg" end
    if data:sub(1, 8) == "\137PNG\r\n\26\n" then return "png" end
    if data:sub(1, 4) == "RIFF" and data:sub(9, 12) == "WEBP" then return "webp" end
    if data:sub(1, 4) == "GIF8" then return "gif" end
end

local function fetch(plugin, url, headers, etag)
    if etag and etag ~= "" then headers["if-none-match"] = etag end
    local chunks, size = {}, 0
    local response, err, status, response_headers = plugin:httpRequest(url, {
        headers = headers, follow_redirects = false,
        sink = function(chunk, sink_err)
            if plugin.abort_sync or sink_err then return nil, "aborted" end
            if chunk then
                size = size + #chunk
                if size > MAX_BYTES then return nil, "cover too large" end
                chunks[#chunks + 1] = chunk
            end
            return 1
        end,
    })
    if plugin.abort_sync then return end
    if tonumber(status) == 304 and headers["if-none-match"] then return "unchanged" end
    if err or not response or tonumber(status) ~= 200 or size == 0 or size > MAX_BYTES then return end
    local data = table.concat(chunks)
    chunks = nil
    local ext = imageExtension(data)
    if not ext then return end
    -- A login page, truncated file or unsupported format must not replace a good cover.
    local ok, preview = pcall(function()
        return require("ui/renderimage"):renderImageData(data, #data, false, 32, 32)
    end)
    if not ok or not preview then return end
    preview:free()
    local tag = response_headers and (response_headers.etag or response_headers.ETag)
    return { data = data, ext = ext, etag = safeETag(tag) }
end

local function stage(path, bytes)
    local f = io.open(path, "wb")
    if not f then return false end
    local wrote = f:write(bytes)
    local closed = f:close()
    if wrote and closed then return true end
    os.remove(path)
    return false
end

-- Use KOReader's flushCustomCover locations and naming. Stage both files
-- beside the destination so disk errors cannot truncate a working cover.
local function install(dir, existing, previous, image, marker, unchanged)
    local target = dir .. "/cover." .. image.ext
    local state = dir .. MARKER
    local tmp, meta = state .. ".image.tmp", state .. ".tmp"
    if not util.makePath(dir) or not stage(meta, marker) then return false end
    if not unchanged and ((existing ~= target and util.fileExists(target)) or not stage(tmp, image.data)) then
        os.remove(meta)
        return false
    end
    if not os.rename(meta, state) then
        os.remove(meta)
        os.remove(tmp)
        return false
    end
    if unchanged then return true end
    if os.rename(tmp, target) then
        if not existing or existing == target or os.remove(existing) then return true end
        os.remove(target)
    end
    os.remove(tmp)
    -- If restoring the old marker also fails, the checksum mismatch protects
    -- the untouched image from being overwritten on a later pass.
    if previous then
        if stage(meta, previous.saved) and not os.rename(meta, state) then os.remove(meta) end
    else
        os.remove(state)
    end
    return false
end

function Covers.apply(plugin, path, book, result)
    local href = book.cover_url
    if not href or href == "" or plugin.abort_sync then return "skipped" end
    local base = plugin:serverBaseUrl()
    local url = plugin:buildServerUrl(href)
    -- Never send OPDS credentials or follow image redirects to another host.
    if url:sub(1, #base + 1) ~= base .. "/" or href:find("[%c\\]") or href:match("^//") then
        return "failed", _("Invalid server cover URL.")
    end
    local provider = plugin:provider()
    local id = tostring(book.book_id or "")
    local session = book.cover_session
    local api = provider.book_cover_path and session and session.base == base and id:match("^%d+$")
    -- BookOrbit's query is an access token. Without a reliable cover
    -- version, revalidate with the response ETag even on an identical URL.
    local version = book.cover_version or (provider.cover_timestamp and provider.cover_timestamp(href))
    local key = sha256(table.concat({provider.id, id, url:match("^[^?]+"), version or ""}, "\n"))
    local existing = DocSettings:findCustomCoverFile(path)
    local previous = existing and owner(existing)
    local same = previous and previous.source == key
    if existing then
        if not previous then return "skipped" end
        if same and version and (not api or previous.quality == "api") then return "skipped" end
        local bytes = read(existing, MAX_BYTES)
        if not bytes or sha256(bytes) ~= previous.digest then return "skipped" end
    end

    result.cover_checks = result.cover_checks + 1
    local image, quality
    if api then
        image = fetch(plugin, plugin:buildServerUrl(provider.book_cover_path(id)),
            plugin:apiAuthHeaders(session.token), same and previous.quality == "api" and previous.etag)
        quality = "api"
    end
    if not image and not plugin.abort_sync then
        -- Never downgrade a full-size cover because of a temporary API failure.
        if previous and previous.quality == "api" and provider.book_cover_path
            and (api or (plugin.api_username or "") ~= "") then
            return "failed", _("Could not refresh the full-size server cover.")
        end
        if same and version then return "skipped" end
        image = fetch(plugin, url, plugin:opdsHeaders(), same and previous.quality == "opds" and previous.etag)
        quality = "opds"
    end
    if plugin.abort_sync or image == "unchanged" then return "skipped" end
    if not image then return "failed", _("Could not download a valid server cover.") end

    local digest = sha256(image.data)
    local unchanged = previous and previous.digest == digest
    if unchanged and same and previous.quality == quality and previous.etag == image.etag then
        return "skipped"
    end
    local marker = table.concat({digest, key, quality, image.etag}, "\n")
    local dirs = previous and {previous.dir} or DocSettings:getCustomLocationCandidates(path)
    for _, dir in ipairs(dirs) do
        if install(dir, existing, previous, image, marker, unchanged) then
            return unchanged and "skipped" or "refreshed"
        end
    end
    return "failed", _("Cannot save KOReader custom cover.")
end

return Covers
