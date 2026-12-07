local M = {}

---@class AngularConfig
M.defaults = {
    -- Force one runner for every command: "job" | "terminal". nil = per-command default.
    runner = nil,
    -- "telescope" (falls back to vim.ui.select when telescope is missing) | "select"
    picker = 'telescope',
    terminal = {
        position = 'botright',
        size = 15,
    },
    output = {
        size = 10,
        -- Close the output split automatically after a successful generate.
        auto_close = false,
    },
    generate = {
        extra_args = { '--defaults' },
        -- Open the main created file after a successful generate.
        open_after = true,
    },
    test = {
        -- Width of the spec tree split.
        width = 65,
        -- Keep ng test running in watch mode (default: single run, --watch=false).
        watch = false,
        -- Extra arguments appended to every ng test run.
        extra_args = {},
    },
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
    M.options = vim.tbl_deep_extend('force', vim.deepcopy(M.defaults), opts or {})
end

return M
