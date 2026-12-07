local M = {}

local function api()
    local ok, a = pcall(require, 'nvim-tree.api')
    return ok and a or nil
end

--- Folder of the nvim-tree node under the cursor (a file → its parent folder).
---@return string|nil
function M.target_dir()
    local a = api()
    if not a then
        return nil
    end
    local node = a.tree.get_node_under_cursor()
    if not node or not node.absolute_path then
        return nil
    end
    if vim.fn.isdirectory(node.absolute_path) == 1 then
        return node.absolute_path
    end
    return vim.fs.dirname(node.absolute_path)
end

function M.reload()
    local a = api()
    if a then
        pcall(a.tree.reload)
    end
end

return M
