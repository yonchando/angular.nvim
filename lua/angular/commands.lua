local M = {}

---@class AngularCliEntry
---@field name string label shown in the picker
---@field args? string[] ng arguments
---@field desc? string
---@field runner? "job"|"terminal"
---@field prompt? string ask for extra arguments with this prompt
---@field insert? boolean enter terminal insert mode (interactive commands)
---@field action? "generate"|"custom"|"test_tree"

---@type AngularCliEntry[]
M.cli = {
    { name = 'serve', args = { 'serve' }, desc = 'Dev server', runner = 'terminal' },
    {
        name = 'serve --open',
        args = { 'serve', '--open' },
        desc = 'Dev server + open browser',
        runner = 'terminal',
    },
    { name = 'build', args = { 'build' }, desc = 'Production build', runner = 'terminal' },
    {
        name = 'build --watch',
        args = { 'build', '--watch' },
        desc = 'Rebuild on change',
        runner = 'terminal',
    },
    { name = 'test', args = { 'test' }, desc = 'Unit tests', runner = 'terminal' },
    { name = 'test (spec tree)', action = 'test_tree', desc = "Tests of the current file's spec" },
    { name = 'lint', args = { 'lint' }, desc = 'Lint', runner = 'terminal' },
    { name = 'e2e', args = { 'e2e' }, desc = 'End-to-end tests', runner = 'terminal' },
    { name = 'generate…', action = 'generate', desc = 'Pick a schematic' },
    {
        name = 'add',
        args = { 'add' },
        desc = 'Add a library',
        prompt = 'ng add ',
        runner = 'terminal',
        insert = true,
    },
    {
        name = 'update',
        args = { 'update' },
        desc = 'Update packages',
        prompt = 'ng update ',
        runner = 'terminal',
        insert = true,
    },
    {
        name = 'extract-i18n',
        args = { 'extract-i18n' },
        desc = 'Extract i18n messages',
        runner = 'terminal',
    },
    { name = 'version', args = { 'version' }, desc = 'Versions', runner = 'job' },
    { name = 'custom…', action = 'custom', desc = 'Type any ng arguments' },
}

M.schematics = {
    { name = 'component', desc = 'c' },
    { name = 'service', desc = 's' },
    { name = 'directive', desc = 'd' },
    { name = 'pipe', desc = 'p' },
    { name = 'interface', desc = 'i  (name [type])' },
    { name = 'class', desc = 'cl' },
    { name = 'enum', desc = 'e' },
    { name = 'guard', desc = 'g' },
    { name = 'interceptor', desc = '' },
    { name = 'resolver', desc = 'r' },
    { name = 'module', desc = 'm' },
    { name = 'environments', desc = '' },
    { name = 'web-worker', desc = '' },
    { name = 'service-worker', desc = '' },
    { name = 'app-shell', desc = '' },
    { name = 'config', desc = '' },
    { name = 'library', desc = 'lib' },
    { name = 'application', desc = 'app' },
}

-- Top-level ng subcommands for :NgCli completion.
M.subcommands = {
    'add',
    'analytics',
    'build',
    'cache',
    'completion',
    'config',
    'deploy',
    'e2e',
    'extract-i18n',
    'generate',
    'lint',
    'new',
    'run',
    'serve',
    'test',
    'update',
    'version',
}

-- Subcommands that are short and non-interactive: run as a job in the output split.
M.job_subcommands = { generate = true, g = true, version = true, v = true }

return M
