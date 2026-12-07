-- Right-side nui.tree of the describe/it blocks in a .spec.ts.
-- <CR> runs ng test filtered to the node under the cursor.
local config = require('angular.config')
local project = require('angular.project')
local spec = require('angular.spec')

local M = {}

local state = {
    split = nil, ---@type NuiSplit|nil
    tree = nil, ---@type NuiTree|nil
    spec_buf = nil, ---@type integer|nil
    spec_path = nil, ---@type string|nil
    root = nil, ---@type string|nil
    target = nil, ---@type { project?: string, builder?: string }|nil
}

local augroup = vim.api.nvim_create_augroup('angular_test_tree', { clear = true })
local karma_warned = false

local function split_valid()
    return state.split ~= nil
        and state.split.winid ~= nil
        and vim.api.nvim_win_is_valid(state.split.winid)
end

--- nui.tree nodes from parsed spec nodes (all expanded).
local function to_tree_nodes(NuiTree, nodes)
    local out = {}
    for _, n in ipairs(nodes) do
        local node = NuiTree.Node({
            id = tostring(n.lnum) .. ':' .. n.full_name,
            text = n.name,
            kind = n.kind,
            lnum = n.lnum,
            end_lnum = n.end_lnum,
            full_name = n.full_name,
        }, to_tree_nodes(NuiTree, n.children))
        node:expand()
        out[#out + 1] = node
    end
    return out
end

local function prepare_node(node)
    local NuiLine = require('nui.line')
    local line = NuiLine()
    line:append(string.rep('  ', node:get_depth() - 1))
    if node:has_children() then
        line:append(node:is_expanded() and ' ' or ' ', 'Comment')
    else
        line:append('  ')
    end
    if node.kind == 'describe' then
        line:append('󰙨 ', 'Function')
    else
        line:append(' ', 'String')
    end
    line:append(node.text)
    return line
end

--- Open `path` at `lnum` in a window already showing it, else in an editing window.
---@param path string
---@param lnum integer
local function open_at(path, lnum)
    local buf = vim.fn.bufadd(path)
    local win
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_buf(w) == buf then
            win = w
            break
        end
    end
    if not win then
        win = require('angular.generate').edit_win()
        if not win then
            vim.cmd('topleft vsplit')
            win = vim.api.nvim_get_current_win()
        end
        vim.api.nvim_set_current_win(win)
        vim.cmd.edit(vim.fn.fnameescape(path))
    end
    vim.api.nvim_set_current_win(win)
    lnum = math.max(1, math.min(lnum, vim.api.nvim_buf_line_count(buf)))
    vim.api.nvim_win_set_cursor(win, { lnum, 0 })
    vim.cmd('normal! zz')
end

--- Deepest node containing `lnum`, else the last node starting at or before it.
local function node_at_line(lnum)
    local containing, preceding
    local function visit(ids)
        for _, id in ipairs(ids) do
            local node = state.tree:get_node(id)
            if node.lnum <= lnum then
                preceding = node
                if node.end_lnum and lnum <= node.end_lnum then
                    containing = node
                end
            end
            visit(node:get_child_ids())
        end
    end
    visit(vim.tbl_map(function(n)
        return n:get_id()
    end, state.tree:get_nodes()))
    return containing or preceding
end

local function focus_node(node)
    if not node or not split_valid() then
        return
    end
    local _, linenr = state.tree:get_node(node:get_id())
    if linenr then
        vim.api.nvim_win_set_cursor(state.split.winid, { linenr, 0 })
    end
end

local function render()
    if not split_valid() or not (state.spec_buf and vim.api.nvim_buf_is_valid(state.spec_buf)) then
        return
    end
    local NuiTree = require('nui.tree')
    local nodes = to_tree_nodes(NuiTree, spec.parse(state.spec_buf))
    if state.tree then
        state.tree:set_nodes(nodes)
    else
        state.tree =
            NuiTree({ bufnr = state.split.bufnr, nodes = nodes, prepare_node = prepare_node })
    end
    state.tree:render()
end

--- <CR> in the test terminal: jump to the stack frame, test or suite on the cursor line.
---@param spec_path string
---@param root string
local function jump_from_output(spec_path, root)
    local row = vim.api.nvim_win_get_cursor(0)[1]
    local lines = vim.api.nvim_buf_get_lines(0, row - 1, row + 1, false)
    local line = lines[1] or ''

    -- Stack frame: path/to/file.ts:42:10
    for file, lnum in line:gmatch('([^%s()]+%.ts):(%d+)') do
        local path = vim.fs.normalize(file)
        if not path:match('^/') then
            path = vim.fs.joinpath(root, path)
        end
        if vim.uv.fs_stat(path) then
            return open_at(path, tonumber(lnum))
        end
    end

    -- Test / suite name; the next line may hold the rest of a wrapped name.
    local buf = vim.fn.bufadd(spec_path)
    vim.fn.bufload(buf)
    local nodes = spec.parse(buf)
    local function clean(s)
        return (s:gsub('%d+%s*ms%s*$', ''))
    end
    local here = spec.squash(clean(line))
    -- Joined match only counts if it starts on this line (a name wrapped onto
    -- the next line), not when it is the next row's own test.
    local node, start = spec.find_by_text(nodes, here .. ' ' .. clean(lines[2] or ''))
    if not (node and start <= #here) then
        node = spec.find_by_text(nodes, here)
    end
    if node then
        return open_at(spec_path, node.lnum)
    end
    vim.notify('angular.nvim: no test found on this line', vim.log.levels.INFO)
end

--- Run ng test for the spec, filtered to `node` (nil = whole file).
---@param node? NuiTree.Node
function M.run(node)
    local root, target = state.root, state.target or {}
    local opts = config.options.test
    local cmd = project.ng_cmd(root)
    cmd[#cmd + 1] = 'test'
    if target.project then
        cmd[#cmd + 1] = target.project
    end
    vim.list_extend(cmd, { '--include', project.relative(state.spec_path, root) })
    if not opts.watch then
        cmd[#cmd + 1] = '--watch=false'
    end
    vim.list_extend(cmd, opts.extra_args or {})

    if node then
        local kind = project.test_kind(target.builder)
        if kind == 'vitest' then
            local pattern = '^' .. spec.name_pattern(node.full_name)
            if node.kind == 'it' then
                pattern = pattern .. '$'
            end
            vim.list_extend(cmd, { '--filter', pattern })
        elseif not karma_warned then
            karma_warned = true
            vim.notify(
                ('angular.nvim: %s has no test-name filter; running the whole spec file'):format(
                    target.builder or 'this test builder'
                ),
                vim.log.levels.WARN
            )
        end
    end

    local spec_path = state.spec_path
    local term_buf = require('angular.runner').run_terminal(cmd, {
        cwd = root,
        key = 'ng-test',
        restart = true,
        -- Same height as the ng generate output split.
        size = config.options.output.size,
    })
    if term_buf and vim.api.nvim_buf_is_valid(term_buf) then
        vim.keymap.set('n', '<CR>', function()
            jump_from_output(spec_path, root)
        end, { buffer = term_buf, nowait = true, desc = 'Jump to test' })
    end
end

local function jump(node)
    if node and node.lnum and state.spec_path then
        open_at(state.spec_path, node.lnum)
    end
end

function M.close()
    if state.split then
        pcall(function()
            state.split:unmount()
        end)
    end
    vim.api.nvim_clear_autocmds({ group = augroup })
    state.split, state.tree = nil, nil
end

local function map_keys()
    local split = state.split
    local function map(lhs, fn, desc)
        split:map('n', lhs, fn, { noremap = true, nowait = true, desc = desc })
    end
    map('<CR>', function()
        M.run(state.tree:get_node())
    end, 'Run test under cursor')
    map('a', function()
        M.run(nil)
    end, 'Run whole spec file')
    for _, lhs in ipairs({ 'o', '<Tab>' }) do
        map(lhs, function()
            jump(state.tree:get_node())
        end, 'Jump to test')
    end
    map('l', function()
        local node = state.tree:get_node()
        if node and node:expand() then
            state.tree:render()
        end
    end, 'Expand')
    map('h', function()
        local node = state.tree:get_node()
        if not node then
            return
        end
        if node:is_expanded() and node:collapse() then
            state.tree:render()
        elseif node:get_parent_id() then
            local parent = state.tree:get_node(node:get_parent_id())
            parent:collapse()
            state.tree:render()
            focus_node(parent)
        end
    end, 'Collapse')
    map('r', render, 'Refresh')
    map('q', M.close, 'Close')
end

--- Open the spec for the current file and show its test tree.
function M.open()
    local ok = pcall(require, 'nui.tree')
    if not ok then
        vim.notify(
            'angular.nvim: :NgTest needs nui.nvim (MunifTanjim/nui.nvim)',
            vim.log.levels.ERROR
        )
        return
    end

    local file = vim.api.nvim_buf_get_name(0)
    local spec_path = spec.spec_for(file)
    if not spec_path then
        vim.notify(
            'angular.nvim: no .spec.ts found for '
                .. (file ~= '' and vim.fn.fnamemodify(file, ':.') or 'this buffer'),
            vim.log.levels.WARN
        )
        return
    end
    local root = project.root(vim.fs.dirname(spec_path))
    if not root then
        vim.notify('angular.nvim: no angular.json found above ' .. spec_path, vim.log.levels.WARN)
        return
    end

    -- Cursor line to preselect, only meaningful if we're already in the spec.
    local cursor_lnum = file == spec_path and vim.api.nvim_win_get_cursor(0)[1] or nil

    M.close()
    if file ~= spec_path then
        local win = require('angular.generate').edit_win()
        if win then
            vim.api.nvim_set_current_win(win)
        end
        vim.cmd.edit(vim.fn.fnameescape(spec_path))
    end
    state.spec_buf = vim.api.nvim_get_current_buf()
    state.spec_path = spec_path
    state.root = root
    state.target = project.test_target(spec_path, root)

    local Split = require('nui.split')
    state.split = Split({
        relative = 'editor',
        position = 'right',
        size = config.options.test.width,
        enter = true,
        buf_options = {
            buftype = 'nofile',
            bufhidden = 'wipe',
            swapfile = false,
            filetype = 'angular-spec-tree',
            modifiable = false,
        },
        win_options = {
            number = false,
            relativenumber = false,
            signcolumn = 'no',
            wrap = false,
            winfixwidth = true,
            cursorline = true,
        },
    })
    state.split:mount()
    state.split:on('BufWipeout', function()
        state.split, state.tree = nil, nil
        vim.api.nvim_clear_autocmds({ group = augroup })
    end)
    map_keys()
    render()

    vim.api.nvim_create_autocmd('BufWritePost', {
        group = augroup,
        buffer = state.spec_buf,
        callback = function()
            vim.schedule(render)
        end,
    })

    if cursor_lnum then
        focus_node(node_at_line(cursor_lnum))
    end
end

return M
