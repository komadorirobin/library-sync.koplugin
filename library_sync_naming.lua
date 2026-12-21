-- Filename profiles and the immutable destinations for one OPDS sync.
-- Keep these independent of KOReader widgets and never cache a rules file
-- across runs. Both the editor and BookOrbit use the same renderer.
local _ = require("gettext")
local lower = require("util").stringLower or string.lower
local M = {}

function M.text(en, sv)
    local language = G_reader_settings and G_reader_settings.readSetting and G_reader_settings:readSetting("language")
    if tostring(language):match("^sv") then return sv end
    return _(en)
end

local T = M.text
M.default_template = "{series_index} - {title} - {author}"
M.templates = {
    manga = "{series} - {series_index} - {title}",
    book_series = "{series} - {series_index} - {title} - {author}",
    standalone = "{title} - {author_sort}",
}

function M.generated(profile)
    return profile == "custom_rules" or profile == "template" or M.templates[profile] ~= nil
end

function M.width(value)
    local width = tonumber(value)
    if width and width >= 1 and width <= 4 and width == math.floor(width) then return width end
    return 2
end

local fields = { title = true, author = true, author_sort = true, series = true, series_index = true }
function M.validate(template, allow_literal)
    if type(template) ~= "string" or template:find("[%c]") then
        return nil, T("Use a single line.", "Använd en enda rad.")
    end
    local unknown
    local rest, count = template:gsub("{([%w_]+)}", function(key)
        if not fields[key] then unknown = key end
        return ""
    end)
    if unknown then
        return nil, string.format(T("Unknown field {%s}", "Okänt fält {%s}"), unknown)
    end
    if rest:find("[{}]") then
        return nil, T("Check the braces around each field.", "Kontrollera klamrarna runt varje fält.")
    end
    if count == 0 and not allow_literal then
        return nil, T("Insert a field such as {title}.", "Lägg till ett fält, t.ex. {title}.")
    end
    return true
end

function M.clean(owner, value)
    if type(value) ~= "string" then
        return nil, T("The custom file name rule did not return text.", "Filnamnsregeln gav ingen text.")
    end
    local name = owner:sanitizeFilenamePart(value:gsub("%c", " "))
    if not name or name:match("^%.") or not name:match("[%w\128-\255]") then
        return nil, T("The custom file name rule returned an empty file name.", "Filnamnsregeln gav ett tomt eller dolt filnamn.")
    end
    return name
end

function M.render(owner, book, template, width)
    local ok, err = M.validate(template)
    if not ok then return nil, err end
    -- Drop absent parts together with their separators. Do this before
    -- interpolation so a dash in an author's name is never a separator.
    local parts = {}
    local values = {
        title = book.title, author = book.author, series = book.series,
        series_index = owner:padSeriesIndex(book.series_index, M.width(width)),
    }
    if template:find("{author_sort}", 1, true) and owner:sanitizeFilenamePart(book.author) then
        values.author_sort = owner:authorSortName(book)
    end
    for part in (template .. " - "):gmatch("(.-) %- ") do
        local populated = false
        local name, count = part:gsub("{([%w_]+)}", function(key)
            local field = owner:sanitizeFilenamePart(values[key])
            if field then populated = true end
            return field or ""
        end)
        if populated or count == 0 then
            name = owner:sanitizeFilenamePart(name)
            if name then parts[#parts + 1] = name end
        end
    end
    return M.clean(owner, table.concat(parts, " - "))
end

-- Check both halves of a shared rules file before evaluating any book.
function M.validRules(rules)
    if type(rules) == "function" then return true end
    if type(rules) ~= "table" or (rules.resolve ~= nil and type(rules.resolve) ~= "function")
        or (rules.fallback ~= nil and type(rules.fallback) ~= "string")
        or (rules.rules ~= nil and type(rules.rules) ~= "table") then return false end
    for _, rule in ipairs(rules.rules or rules) do
        if type(rule) ~= "table" or (rule.when ~= nil and type(rule.when) ~= "function")
            or (rule.path ~= nil and type(rule.path) ~= "string")
            or (rule.folder ~= nil and type(rule.folder) ~= "string")
            or (rule.fallback ~= nil and type(rule.fallback) ~= "string") then return false end
    end
    return true
end

-- A custom name does not by itself require a BookOrbit detail fetch.
-- Callbacks needing genres may request them explicitly. Folder rules
-- retain the existing category requirements.
function M.needsCategories(rules)
    if type(rules) ~= "table" then return false end
    if rules.needs_categories == true then return true end
    for _, rule in ipairs(rules.rules or rules) do
        if rule.filename and (rule.genre or rule.genres or rule.tag or rule.tags) then return true end
    end
    return false
end

function M.pathKey(path)
    -- Avoid collisions on case-insensitive reader filesystems without
    -- discarding punctuation, accents or directory boundaries.
    path = path:gsub("\\", "/"):gsub("/+", "/")
    return lower(path)
end

-- Only a stable server identifier or acquisition URL can identify a
-- repeated feed entry. Two books can share both the title and author.
local function sameBook(owner, a, b)
    local key = owner:remoteBookKey(a)
    return key and not key:match("^meta:") and key == owner:remoteBookKey(b)
        and owner:bookOrbitFileId(a) == owner:bookOrbitFileId(b)
end

local function label(book)
    local id = book.book_file_id or book.book_id
    return (book.title or "?") .. (id and (" (#" .. tostring(id) .. ")") or "")
end

function M.plan(owner, books, default_rules_file)
    local generated = M.generated(owner.filename_profile)
    if not generated and owner.routing_profile ~= "custom" then return true end
    if #books == 0 then return true end

    local worker = setmetatable({}, { __index = owner })
    if owner.filename_profile == "custom_rules" or owner.routing_profile == "custom" then
        local path = owner.path_rules_file or default_rules_file
        local ok, rules = pcall(dofile, path)
        if not ok or not M.validRules(rules) then
            return false, string.format(T("Could not load the custom rules file %s. No books were downloaded.",
                "Kunde inte läsa regelfilen %s. Inga böcker hämtades."), path)
        end
        worker._path_rules = rules
    end

    local plan = { paths = {}, books = {}, root = owner.local_path, generated = generated, profile = owner.filename_profile }
    local used = {}
    for _, book in ipairs(books) do
        local ok, relative = pcall(worker.preferredDownloadRelativePath, worker, book)
        if not ok then
            return false, string.format(T('Custom file name rules could not name "%s":\n\n%s\n\nNo books were downloaded.',
                'Kunde inte skapa filnamn för ”%s”.\n\n%s\n\nInga böcker hämtades.'), book.title or "?", tostring(relative))
        end
        local key = M.pathKey(relative)
        local previous = used[key]
        if not previous then
            used[key] = book
            plan.books[#plan.books + 1] = book
        elseif not sameBook(owner, previous, book) then
            return false, string.format(T('Two books would use the same file:\n%s\n\n%s\n%s\n\nChange the naming or folder rules. No books were downloaded.',
                'Två böcker skulle få samma filnamn:\n%s\n\n%s\n%s\n\nÄndra filnamns- eller mappreglerna. Inga böcker hämtades.'),
                relative, label(previous), label(book))
        end
        plan.paths[book] = relative
    end
    return true, nil, plan
end

function M.occupied(path)
    return string.format(T("A different or unidentified book already occupies %s. The file was left untouched.",
        "En annan eller oidentifierad bok finns redan på %s. Filen lämnades orörd."), path)
end

return M
