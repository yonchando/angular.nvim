local config = require('angular.config')

local M = {}

local function strip_ansi(s)
    return (s:gsub('\27%[[%d;?]*[%a]', ''):gsub('\r', ''))
end

--- Run a short command as a job, streaming output into the bottom split.
---@param cmd string[]
---@param opts { cwd: string, root?: string, on_exit?: fun(code: integer, lines: string[]) }
function M.run_job(cmd, opts)
    local output = require('angular.output')
    local shown_cwd = opts.root and require('angular.project').relative(opts.cwd, opts.root)
        or opts.cwd
    if shown_cwd == '' then
        shown_cwd = '.'
    end
    output.open(('%s  (cwd: %s)'):format(table.concat(cmd, ' '), shown_cwd))

    local collected = {}
    local function handler()
        local pending = ''
        return function(_, data)
            local lines
            if data then
                lines = vim.split(pending .. data, '\n', { plain = true })
                pending = table.remove(lines)
            elseif pending ~= '' then
                lines, pending = { pending }, ''
            else
                return
            end
            for i, l in ipairs(lines) do
                lines[i] = strip_ansi(l)
                collected[#collected + 1] = lines[i]
            end
            vim.schedule(function()
                output.append(lines)
            end)
        end
    end

    local ok, err = pcall(vim.system, cmd, {
        cwd = opts.cwd,
        text = true,
        env = { NO_COLOR = '1', FORCE_COLOR = '0', NG_CLI_ANALYTICS = 'false' },
        stdout = handler(),
        stderr = handler(),
    }, function(res)
        vim.schedule(function()
            output.finish(res.code)
            if opts.on_exit then
                opts.on_exit(res.code, collected)
            end
        end)
    end)
    if not ok then
        output.append({ tostring(err) })
        output.finish(127)
    end
end

-- Terminals keyed by command string, so re-running toggles the same one.
local terms = {}

local function open_window(buf, size)
    local t = config.options.terminal
    vim.cmd(('%s %dsplit'):format(t.position, size or t.size))
    local win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(win, buf)
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = 'no'
    return win
end

--- Run a long-running / interactive command in a :terminal split.
--- Running the same command again while it's alive toggles its window.
--- With `restart`, a running job for the key is stopped and replaced instead.
--- `size` overrides the split height (default: terminal.size).
---@param cmd string[]
---@param opts { cwd: string, key?: string, insert?: boolean, restart?: boolean, size?: integer }
---@return integer|nil buf the terminal buffer
function M.run_terminal(cmd, opts)
    local key = opts.key or table.concat(cmd, ' ')
    local t = terms[key]

    if t and t.running and opts.restart then
        pcall(vim.fn.jobstop, t.job)
        t.running = false
    end

    if t and vim.api.nvim_buf_is_valid(t.buf) and t.running then
        if t.win and vim.api.nvim_win_is_valid(t.win) then
            vim.api.nvim_win_hide(t.win)
            t.win = nil
        else
            t.win = open_window(t.buf, opts.size)
        end
        return t.buf
    end

    -- Reuse the old window if a finished terminal for this command is still visible.
    local win
    if
        t
        and t.win
        and vim.api.nvim_win_is_valid(t.win)
        and vim.api.nvim_win_get_buf(t.win) == t.buf
    then
        win = t.win
        vim.api.nvim_set_current_win(win)
    end
    local old_buf = t and t.buf

    local buf = vim.api.nvim_create_buf(false, false)
    if win then
        vim.api.nvim_win_set_buf(win, buf)
    else
        win = open_window(buf, opts.size)
    end
    if old_buf and vim.api.nvim_buf_is_valid(old_buf) then
        pcall(vim.api.nvim_buf_delete, old_buf, { force = true })
    end

    local entry = { buf = buf, win = win, running = true }
    terms[key] = entry
    local job_opts = {
        cwd = opts.cwd,
        on_exit = function()
            entry.running = false
        end,
    }
    local job
    if vim.fn.has('nvim-0.11') == 1 then
        job_opts.term = true
        job = vim.fn.jobstart(cmd, job_opts)
    else
        job = vim.fn.termopen(cmd, job_opts)
    end
    if job <= 0 then
        entry.running = false
        vim.notify('angular.nvim: failed to start ' .. table.concat(cmd, ' '), vim.log.levels.ERROR)
        return buf
    end
    entry.job = job
    vim.b[buf].angular_cmd = key

    if opts.insert then
        vim.cmd.startinsert()
    else
        vim.cmd('normal! G')
    end
    return buf
end

--- Pick a runner: forced config value > entry preference > default.
---@param preferred? "job"|"terminal"
function M.kind(preferred)
    return config.options.runner or preferred or 'terminal'
end

return M
