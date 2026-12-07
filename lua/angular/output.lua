-- Bottom output split for short job commands (ng generate …).
-- Layout:
--   $ ng generate component foo --defaults  (cwd: src/app)
--   CREATE src/app/foo/foo.ts (…)           <- streamed live
--   ✔ done (exit 0)                         <- status line, always last
local M = {}

local ns = vim.api.nvim_create_namespace('angular_output')
local state = { split = nil, buf = nil, win = nil }

local function buf_valid()
    return state.buf ~= nil and vim.api.nvim_buf_is_valid(state.buf)
end

local function win_valid()
    return state.win ~= nil and vim.api.nvim_win_is_valid(state.win)
end

local function set_lines(start, finish, lines)
    if not buf_valid() then
        return
    end
    vim.bo[state.buf].modifiable = true
    vim.api.nvim_buf_set_lines(state.buf, start, finish, false, lines)
    vim.bo[state.buf].modifiable = false
end

local function scroll_bottom()
    if win_valid() and buf_valid() then
        vim.api.nvim_win_set_cursor(state.win, { vim.api.nvim_buf_line_count(state.buf), 0 })
    end
end

local function hl_line(row, group)
    vim.api.nvim_buf_set_extmark(state.buf, ns, row, 0, { line_hl_group = group })
end

local function setup_buffer(buf)
    for _, lhs in ipairs({ 'q', '<Esc>' }) do
        vim.keymap.set(
            'n',
            lhs,
            M.close,
            { buffer = buf, nowait = true, silent = true, desc = 'Close ng output' }
        )
    end
end

local function create()
    local size = require('angular.config').options.output.size
    local ok, Split = pcall(require, 'nui.split')
    if ok then
        local split = Split({
            relative = 'editor',
            position = 'bottom',
            size = size,
            enter = false,
            buf_options = {
                buftype = 'nofile',
                bufhidden = 'wipe',
                swapfile = false,
                filetype = 'angular-output',
                modifiable = false,
            },
            win_options = {
                number = false,
                relativenumber = false,
                signcolumn = 'no',
                wrap = false,
                winfixheight = true,
            },
        })
        split:mount()
        state.split, state.buf, state.win = split, split.bufnr, split.winid
    else
        -- Fallback without nui.nvim: plain scratch split.
        local prev = vim.api.nvim_get_current_win()
        vim.cmd(('botright %dsplit'):format(size))
        state.win = vim.api.nvim_get_current_win()
        state.buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_win_set_buf(state.win, state.buf)
        vim.bo[state.buf].bufhidden = 'wipe'
        vim.bo[state.buf].filetype = 'angular-output'
        vim.bo[state.buf].modifiable = false
        for opt, val in pairs({
            number = false,
            relativenumber = false,
            signcolumn = 'no',
            wrap = false,
            winfixheight = true,
        }) do
            vim.wo[state.win][opt] = val
        end
        vim.api.nvim_set_current_win(prev)
    end
    setup_buffer(state.buf)
end

function M.close()
    if state.split then
        pcall(function()
            state.split:unmount()
        end)
    elseif win_valid() then
        pcall(vim.api.nvim_win_close, state.win, true)
    end
    state.split, state.buf, state.win = nil, nil, nil
end

--- Open (or reset) the split and show the command on the first line.
---@param cmd_line string
function M.open(cmd_line)
    M.close()
    create()
    set_lines(0, -1, { '$ ' .. cmd_line, '⏳ running…' })
    hl_line(0, 'Title')
    hl_line(1, 'Comment')
end

--- Append output lines above the status line.
---@param lines string[]
function M.append(lines)
    if #lines == 0 or not buf_valid() then
        return
    end
    set_lines(-2, -2, lines)
    scroll_bottom()
end

--- Replace the status line with the exit result.
---@param code integer
function M.finish(code)
    if not buf_valid() then
        return
    end
    local last = vim.api.nvim_buf_line_count(state.buf) - 1
    vim.api.nvim_buf_clear_namespace(state.buf, ns, last, -1)
    if code == 0 then
        set_lines(-2, -1, { '✔ done (exit 0)' })
        hl_line(last, 'DiagnosticOk')
    else
        set_lines(-2, -1, { ('✘ failed (exit %d)'):format(code) })
        hl_line(last, 'DiagnosticError')
    end
    scroll_bottom()
end

return M
