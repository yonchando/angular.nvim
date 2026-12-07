local M = {}

--- Find the Angular workspace root (folder containing angular.json).
---@param path? string file or directory to search upward from
---@return string|nil
function M.root(path)
    path = path or M.current_dir()
    return vim.fs.root(path, 'angular.json')
end

--- Command prefix for the Angular CLI: local install → global ng → npx ng.
---@param root string
---@return string[]
function M.ng_cmd(root)
    local local_ng = vim.fs.joinpath(root, 'node_modules', '.bin', 'ng')
    if vim.fn.executable(local_ng) == 1 then
        return { local_ng }
    end
    if vim.fn.executable('ng') == 1 then
        return { 'ng' }
    end
    return { 'npx', 'ng' }
end

--- Folder that best represents "here": the nvim-tree node under the cursor,
--- the current file's folder, or the cwd.
---@return string
function M.current_dir()
    if vim.bo.filetype == 'NvimTree' then
        local dir = require('angular.nvim_tree').target_dir()
        if dir then
            return dir
        end
    end
    local name = vim.api.nvim_buf_get_name(0)
    if vim.bo.buftype == '' and name ~= '' then
        return vim.fs.dirname(name)
    end
    return vim.uv.cwd()
end

--- Path of `path` relative to `root` (for display).
function M.relative(path, root)
    local rel = vim.fs.relpath and vim.fs.relpath(root, path) or vim.fn.fnamemodify(path, ':.')
    return (rel == nil or rel == '') and '.' or rel
end

--- The angular.json project that owns `file`, and its test builder.
--- Picks the project whose root/sourceRoot is the longest prefix of the file path.
---@param file string absolute path
---@param root string workspace root
---@return { project?: string, builder?: string }
function M.test_target(file, root)
    local ok, json = pcall(function()
        return vim.json.decode(
            table.concat(vim.fn.readfile(vim.fs.joinpath(root, 'angular.json')), '\n')
        )
    end)
    if not ok or type(json) ~= 'table' or type(json.projects) ~= 'table' then
        return {}
    end
    local rel = M.relative(file, root)
    local best, best_len = nil, -1
    for name, proj in pairs(json.projects) do
        for _, dir in ipairs({ proj.root or '', proj.sourceRoot or '' }) do
            dir = dir:gsub('/+$', '')
            local match = dir == '' or rel == dir or vim.startswith(rel, dir .. '/')
            if match and #dir > best_len then
                best, best_len = name, #dir
            end
        end
    end
    if not best then
        return {}
    end
    local test = vim.tbl_get(json.projects[best], 'architect', 'test')
        or vim.tbl_get(json.projects[best], 'targets', 'test')
    return { project = best, builder = test and test.builder }
end

--- "vitest" (unit-test builder), "karma", or "other".
---@param builder? string
function M.test_kind(builder)
    builder = builder or ''
    if builder:match('unit%-test') or builder:match('vitest') then
        return 'vitest'
    elseif builder:match('karma') then
        return 'karma'
    end
    return 'other'
end

return M
