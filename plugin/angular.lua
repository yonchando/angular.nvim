if vim.g.loaded_angular_nvim then
    return
end
vim.g.loaded_angular_nvim = true

vim.api.nvim_create_user_command('NgCli', function(o)
    require('angular').cli(o.args)
end, {
    nargs = '*',
    desc = 'Angular CLI: pick a command, or run :NgCli <args>',
    complete = function(arglead, cmdline)
        return require('angular').complete(arglead, cmdline)
    end,
})

vim.api.nvim_create_user_command('NgGenerate', function(o)
    require('angular').generate(o.fargs[1])
end, {
    nargs = '?',
    desc = 'Angular CLI: ng generate <schematic> in the current folder',
    complete = function(arglead)
        return require('angular').complete_schematic(arglead)
    end,
})

vim.api.nvim_create_user_command('NgTest', function()
    require('angular').test_tree()
end, {
    desc = "Angular: open the current file's .spec.ts with a describe/it tree (<CR> runs ng test)",
})

vim.api.nvim_create_user_command('NgRelated', function()
    require('angular').related()
end, {
    desc = 'Angular: open the ts / html / spec / style of the current file in a new tab',
})
