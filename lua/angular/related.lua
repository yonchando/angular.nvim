-- Jump between a component's ts / html / spec / style files.
local M = {}

local KINDS = {
    { key = '1', kind = 'ts', label = 'ts' },
    { key = '2', kind = 'html', label = 'html' },
    { key = '3', kind = 'test', label = 'test' },
    { key = '4', kind = 'style', label = 'style' },
}

local STYLE_EXTS = { '.scss', '.sass', '.less', '.css' }

local function exists(path)
    return path and vim.uv.fs_stat(path) and path or nil
end

--- Kind of `path` and its path without the kind's extension.
---@return string|nil kind, string|nil base
local function split(path)
    local base = path:match('^(.*)%.spec%.ts$')
    if base then
        return 'test', base
    end
    base = path:match('^(.*)%.ts$')
    if base then
        return 'ts', base
    end
    base = path:match('^(.*)%.html$')
    if base then
        return 'html', base
    end
    for _, ext in ipairs(STYLE_EXTS) do
        base = path:match('^(.*)' .. vim.pesc(ext) .. '$')
        if base then
            return 'style', base
        end
    end
end

--- First existing `<base><ext>` for a kind.
local function with_base(base, kind)
    if kind == 'ts' then
        return exists(base .. '.ts')
    elseif kind == 'html' then
        return exists(base .. '.html')
    elseif kind == 'test' then
        return exists(base .. '.spec.ts')
    end
    for _, ext in ipairs(STYLE_EXTS) do
        if exists(base .. ext) then
            return base .. ext
        end
    end
end

--- Files named in a component's decorator: { html?, style? } (absolute, existing).
local function decorator_refs(ts)
    local ok, lines = pcall(vim.fn.readfile, ts)
    if not ok then
        return {}
    end
    local text = table.concat(lines, '\n')
    local dir = vim.fs.dirname(ts)
    local function abs(rel)
        return rel and exists(vim.fn.simplify(vim.fs.joinpath(dir, rel)))
    end
    local q = '[\'"`]'
    return {
        html = abs(text:match('templateUrl%s*:%s*' .. q .. '(.-)' .. q)),
        style = abs(text:match('styleUrl%s*:%s*' .. q .. '(.-)' .. q))
            or abs(text:match('styleUrls%s*:%s*%[%s*' .. q .. '(.-)' .. q)),
    }
end

--- The .ts in `dir` whose decorator names `path` (as templateUrl or styleUrl[s]).
local function owner_in_dir(dir, path)
    for name, type in vim.fs.dir(dir) do
        if type == 'file' and name:match('%.ts$') and not name:match('%.spec%.ts$') then
            local ts = vim.fs.joinpath(dir, name)
            local refs = decorator_refs(ts)
            if refs.html == path or refs.style == path then
                return ts
            end
        end
    end
end

--- Angular puts a component in a folder named after it: `<dir>/<dirname>[.component]`.
local function by_folder(dir, kind)
    local name = vim.fs.basename(dir)
    return with_base(vim.fs.joinpath(dir, name .. '.component'), kind)
        or with_base(vim.fs.joinpath(dir, name), kind)
end

--- Related files of `path`, by kind.
---@param path string
---@return table<string, string>|nil files, string|nil current kind
function M.find(path)
    local kind, base = split(path)
    if not kind then
        return nil
    end
    local dir = vim.fs.dirname(path)

    local ts = kind == 'ts' and path
        or with_base(base, 'ts')
        or (kind ~= 'test' and owner_in_dir(dir, path) or nil)
        or by_folder(dir, 'ts')
    local ts_base = ts and ts:gsub('%.ts$', '') or base
    local refs = ts and decorator_refs(ts) or {}

    -- Folder-named files belong to the folder's component: only use them when it is ours.
    local folder_ts = by_folder(dir, 'ts')
    local use_folder = not ts or ts == folder_ts

    local files = { ts = ts }
    for _, k in ipairs({ 'html', 'test', 'style' }) do
        files[k] = with_base(base, k)
            or with_base(ts_base, k)
            or refs[k]
            or (use_folder and by_folder(dir, k) or nil)
    end
    files[kind] = nil
    for k, f in pairs(files) do
        if f == path then
            files[k] = nil
        end
    end
    return files, kind
end

--- vim.ui.select of `[1] ts  [2] html  [3] test  [4] style` (current and missing ones skipped)
--- and open the chosen file in a new tab.
function M.open()
    local path = vim.api.nvim_buf_get_name(0)
    local files = path ~= '' and M.find(vim.fs.normalize(path)) or nil
    local items = {}
    for _, k in ipairs(KINDS) do
        if files and files[k.kind] then
            items[#items + 1] = { key = k.key, label = k.label, path = files[k.kind] }
        end
    end
    if #items == 0 then
        vim.notify('angular.nvim: no related ts/html/spec/style file', vim.log.levels.WARN)
        return
    end

    vim.ui.select(items, {
        prompt = 'Open in new tab',
        format_item = function(item)
            return ('[%s] %-6s %s'):format(item.key, item.label, vim.fs.basename(item.path))
        end,
    }, function(item)
        if item then
            vim.cmd.tabedit(vim.fn.fnameescape(item.path))
        end
    end)
end

return M
