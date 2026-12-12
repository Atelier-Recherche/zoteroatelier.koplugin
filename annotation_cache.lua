-- Session-memory cache for annotation panel / DB list hot paths.
-- Not persisted: invalidated on sync, path-cache clear, PDF clear, attach.

local AnnotationCache = {}

-- attachment_key -> { libVersion = number, list = table }
local _db_annots = {}

-- normalized_path -> { fingerprint = string, list = table, attachment_key = string|nil }
local _panel = {}

-- attachment_key -> { [norm_path] = true }
local _key_paths = {}

-- norm_path -> attachment_key
local _path_keys = {}

local function normPath(p)
    if p == nil or p == "" then
        return nil
    end
    return tostring(p):gsub("\\", "/")
end

local function dropPanelPath(n)
    if not n then
        return
    end
    local entry = _panel[n]
    local ak = entry and entry.attachment_key or _path_keys[n]
    _panel[n] = nil
    _path_keys[n] = nil
    if ak and _key_paths[ak] then
        _key_paths[ak][n] = nil
        if next(_key_paths[ak]) == nil then
            _key_paths[ak] = nil
        end
    end
end

local function dropDbKey(key)
    if not key then
        return
    end
    _db_annots[key] = nil
    local paths = _key_paths[key]
    if paths then
        for n, _ in pairs(paths) do
            _panel[n] = nil
            _path_keys[n] = nil
        end
        _key_paths[key] = nil
    end
end

--- Invalidate by attachment key, file path, or "all"/nil.
function AnnotationCache.invalidate(what)
    if what == nil or what == "all" then
        _db_annots = {}
        _panel = {}
        _key_paths = {}
        _path_keys = {}
        return
    end
    local s = tostring(what)
    dropDbKey(s)
    local n = normPath(s)
    if n then
        dropPanelPath(n)
        -- Path may differ only by separators from the key string above.
        if n ~= s then
            dropDbKey(n)
        end
    end
end

function AnnotationCache.getDbAnnots(attachment_key, lib_version)
    if not attachment_key then
        return nil
    end
    local e = _db_annots[attachment_key]
    if e and e.libVersion == lib_version and type(e.list) == "table" then
        return e.list
    end
    return nil
end

function AnnotationCache.setDbAnnots(attachment_key, lib_version, list)
    if not attachment_key or type(list) ~= "table" then
        return
    end
    _db_annots[attachment_key] = {
        libVersion = lib_version,
        list = list,
    }
end

function AnnotationCache.peekPanelMerged(file_path)
    local n = normPath(file_path)
    if not n then
        return nil
    end
    return _panel[n]
end

function AnnotationCache.getPanelMerged(file_path, fingerprint)
    local e = AnnotationCache.peekPanelMerged(file_path)
    if e and e.fingerprint == fingerprint and type(e.list) == "table" then
        return e
    end
    return nil
end

function AnnotationCache.setPanelMerged(file_path, fingerprint, list, attachment_key)
    local n = normPath(file_path)
    if not n or type(list) ~= "table" or fingerprint == nil then
        return
    end
    dropPanelPath(n)
    _panel[n] = {
        fingerprint = fingerprint,
        list = list,
        attachment_key = attachment_key,
    }
    if attachment_key then
        _path_keys[n] = attachment_key
        _key_paths[attachment_key] = _key_paths[attachment_key] or {}
        _key_paths[attachment_key][n] = true
    end
end

--- Build a freshness fingerprint for the document annotations panel.
-- Parts: libVersion|attachment_key|local_count|mtime|size
function AnnotationCache.panelFingerprint(parts)
    parts = parts or {}
    return table.concat({
        tostring(parts.libVersion or 0),
        tostring(parts.attachment_key or ""),
        tostring(parts.local_count or 0),
        tostring(parts.mtime or 0),
        tostring(parts.size or 0),
    }, "|")
end

return AnnotationCache
