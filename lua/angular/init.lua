local config = require('angular.config')
local project = require('angular.project')
local commands = require('angular.commands')
local runner = require('angular.runner')

local M = {}

---@param opts? AngularConfig
function M.setup(opts)
    config.setup(opts)
end

local function find_root()
    local root = project.root()
    if not root then
        vim.notify(
            'angular.nvim: not inside an Angular workspace (no angular.json)',
            vim.log.levels.WARN
        )
    end
    return root
end

--- Run raw ng arguments, choosing job vs terminal.
---@param args string[]
---@param root string
---@param entry? AngularCliEntry
local function run_args(args, root, entry)
    local sub = args[1]
    local here = project.current_dir()
    -- Generate runs from "here" so files land in the current folder.
    if sub == 'generate' or sub == 'g' then
        if #args < 2 then
            return require('angular.generate').run(nil, here)
        end
        if #args < 3 then
            return require('angular.generate').run(args[2], here)
        end
        return require('angular.generate').exec(
            vim.list_slice(args, 2),
            project.root(here) and here or root,
            root
        )
    end

    local preferred = entry and entry.runner
        or (commands.job_subcommands[sub] and 'job' or 'terminal')
    local cmd = project.ng_cmd(root)
    vim.list_extend(cmd, args)
    if runner.kind(preferred) == 'job' then
        runner.run_job(cmd, { cwd = root, root = root })
    else
        runner.run_terminal(cmd, { cwd = root, insert = entry and entry.insert })
    end
end

---@param entry AngularCliEntry
---@param root string
local function run_entry(entry, root)
    if entry.action == 'generate' then
        return require('angular.generate').run(nil, project.current_dir())
    end
    if entry.action == 'test_tree' then
        return M.test_tree()
    end
    if entry.action == 'custom' then
        return vim.ui.input({ prompt = 'ng ' }, function(input)
            if input and vim.trim(input) ~= '' then
                run_args(vim.split(vim.trim(input), '%s+'), root)
            end
        end)
    end
    if entry.prompt then
        return vim.ui.input({ prompt = entry.prompt }, function(input)
            if input == nil then
                return
            end
            local args = vim.deepcopy(entry.args)
            if vim.trim(input) ~= '' then
                vim.list_extend(args, vim.split(vim.trim(input), '%s+'))
            end
            run_args(args, root, entry)
        end)
    end
    run_args(entry.args, root, entry)
end

--- :NgCli [args] — no args opens the picker.
---@param args? string
function M.cli(args)
    local root = find_root()
    if not root then
        return
    end
    if args and vim.trim(args) ~= '' then
        return run_args(vim.split(vim.trim(args), '%s+'), root)
    end
    require('angular.picker').select(commands.cli, { prompt = 'ng' }, function(entry)
        run_entry(entry, root)
    end)
end

--- Generate a schematic in `dir` (default: current folder).
---@param schematic? string
---@param dir? string
function M.generate(schematic, dir)
    require('angular.generate').run(schematic, dir)
end

--- Generate in the folder of the nvim-tree node under the cursor.
--- Map this in nvim-tree's on_attach.
---@param schematic? string
function M.generate_from_tree(schematic)
    local dir = require('angular.nvim_tree').target_dir()
    if not dir then
        vim.notify('angular.nvim: no nvim-tree node under cursor', vim.log.levels.WARN)
        return
    end
    require('angular.generate').run(schematic, dir)
end

--- Open the .spec.ts for the current file with a tree of its describe/it blocks.
--- <CR> in the tree runs ng test for the block under the cursor.
function M.test_tree()
    require('angular.test_tree').open()
end

--- Pick [1] ts [2] html [3] test [4] style of the current file and open it in a new tab.
function M.related()
    require('angular.related').open()
end

local function filter(list, lead)
    return vim.tbl_filter(function(s)
        return vim.startswith(s, lead)
    end, list)
end

local function schematic_names()
    return vim.tbl_map(function(s)
        return s.name
    end, commands.schematics)
end

--- Completion for :NgCli.
function M.complete(arglead, cmdline)
    local words = vim.split(cmdline, '%s+', { trimempty = true })
    local nargs = #words - (arglead == '' and 0 or 1) -- completed words incl. command name
    if nargs <= 1 then
        return filter(commands.subcommands, arglead)
    end
    if nargs == 2 and (words[2] == 'generate' or words[2] == 'g') then
        return filter(schematic_names(), arglead)
    end
    return {}
end

--- Completion for :NgGenerate.
function M.complete_schematic(arglead)
    return filter(schematic_names(), arglead)
end

return M
