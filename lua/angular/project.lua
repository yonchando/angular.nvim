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

return M
