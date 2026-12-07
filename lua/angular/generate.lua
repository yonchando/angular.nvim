local config = require('angular.config')
local project = require('angular.project')
local runner = require('angular.runner')

local M = {}

--- Main file from `CREATE <path> (<n> bytes)` lines: first non-spec .ts, else first file.
---@param lines string[]
---@return string|nil path relative to the workspace root
function M.main_file(lines)
    local created = {}
    for _, l in ipairs(lines) do
        local path = l:match('^%s*CREATE%s+(%S+)')
        if path then
            created[#created + 1] = path
        end
    end
    for _, p in ipairs(created) do
        if p:match('%.ts$') and not p:match('%.spec%.ts$') then
            return p
        end
    end
    return created[1]
end

-- A normal editing window (not nvim-tree, not the output split, not floating).
local function edit_win()
    local cur = vim.api.nvim_get_current_win()
    local function usable(win)
        local buf = vim.api.nvim_win_get_buf(win)
        return vim.api.nvim_win_get_config(win).relative == ''
            and vim.bo[buf].buftype == ''
            and vim.bo[buf].filetype ~= 'NvimTree'
    end
    if usable(cur) then
        return cur
    end
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if usable(win) then
            return win
        end
    end
end

local function open_file(path)
    local win = edit_win()
    if win then
        vim.api.nvim_set_current_win(win)
    else
        vim.cmd('botright vsplit')
    end
    vim.cmd.edit(vim.fn.fnameescape(path))
end

--- Run `ng generate` with already-parsed arguments, in `dir`.
---@param args string[] e.g. { "component", "foo" }
---@param dir string
---@param root string
function M.exec(args, dir, root)
    local opts = config.options
    local cmd = project.ng_cmd(root)
    vim.list_extend(cmd, { 'generate' })
    vim.list_extend(cmd, args)
    for _, extra in ipairs(opts.generate.extra_args) do
        if not vim.tbl_contains(cmd, extra) then
            cmd[#cmd + 1] = extra
        end
    end

    runner.run_job(cmd, {
        cwd = dir,
        root = root,
        on_exit = function(code, lines)
            require('angular.nvim_tree').reload()
            if code ~= 0 then
                return
            end
            if opts.output.auto_close then
                require('angular.output').close()
            end
            if opts.generate.open_after then
                local file = M.main_file(lines)
                if file then
                    open_file(vim.fs.joinpath(root, file))
                end
            end
        end,
    })
end

--- Pick a schematic (if not given), ask for the name, and generate in `dir`.
---@param schematic? string
---@param dir? string
function M.run(schematic, dir)
    dir = dir or project.current_dir()
    local root = project.root(dir)
    if not root then
        vim.notify('angular.nvim: no angular.json found above ' .. dir, vim.log.levels.WARN)
        return
    end

    if not schematic or schematic == '' then
        require('angular.picker').select(
            require('angular.commands').schematics,
            { prompt = 'ng generate' },
            function(item)
                M.run(item.name, dir)
            end
        )
        return
    end

    local rel = project.relative(dir, root)
    vim.ui.input(
        { prompt = ('ng g %s [%s] name: '):format(schematic, rel ~= '' and rel or '.') },
        function(input)
            input = input and vim.trim(input) or ''
            if input == '' then
                return
            end
            local args = { schematic }
            vim.list_extend(args, vim.split(input, '%s+'))
            M.exec(args, dir, root)
        end
    )
end

return M
