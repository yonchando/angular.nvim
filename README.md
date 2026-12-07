# angular.nvim

Angular CLI helpers for Neovim (0.11+).

- `:NgCli`: Telescope dropdown of ng commands (serve, build, test, generate…, add, …).
- `:NgCli <args>`: run any ng arguments directly, with completion.
- `:NgGenerate [schematic]`: `ng generate` in the current folder.
- nvim-tree: generate component, service, pipe, directive, interface, … in the folder under the cursor.

## How commands run

| Kind | Where |
|---|---|
| `generate`, `version` (short) | A bottom **nui split**. Line 1 is the command, output streams in live, and the last line shows `✔ done` / `✘ failed`. After a generate, nvim-tree reloads and the main created file opens. `q` / `<Esc>` closes the split. |
| `serve`, `build`, `test`, `add`, … (long or interactive) | A `:terminal` split, so colors and prompts work. Running the same command again toggles its window. |

To force one runner for everything: `setup({ runner = "job" | "terminal" })`.

## Install (lazy.nvim)

```lua
{
  "yonchando/angular.nvim",
  dependencies = {
    "MunifTanjim/nui.nvim",            -- optional: output split (falls back to :split)
    "nvim-telescope/telescope.nvim",   -- optional: picker (falls back to vim.ui.select)
  },
  cmd = { "NgCli", "NgGenerate" },
  opts = {},
}
```

## nvim-tree keymaps

```lua
require("nvim-tree").setup({
  on_attach = function(bufnr)
    local api = require("nvim-tree.api")
    api.config.mappings.default_on_attach(bufnr)
    local ng = function(s) return function() require("angular").generate_from_tree(s) end end
    local o = function(desc) return { buffer = bufnr, desc = desc, nowait = true } end
    vim.keymap.set("n", "<leader>ng", ng(),            o("ng generate (pick)"))
    vim.keymap.set("n", "<leader>nc", ng("component"), o("ng g component"))
    vim.keymap.set("n", "<leader>ns", ng("service"),   o("ng g service"))
    vim.keymap.set("n", "<leader>ni", ng("interface"), o("ng g interface"))
  end,
})
```

On a folder node, files are generated inside that folder. On a file node, they go in the file's parent folder.

## Options (defaults)

```lua
{
  runner = nil,                 -- "job" | "terminal" to force one
  picker = "telescope",         -- or "select"
  terminal = { position = "botright", size = 15 },
  output = { size = 10, auto_close = false },
  generate = { extra_args = { "--defaults" }, open_after = true },
}
```

The ng executable is picked in this order: `<root>/node_modules/.bin/ng`, then global `ng`, then `npx ng`.
