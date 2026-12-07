# angular.nvim

Angular CLI helpers for Neovim (0.11+).

- `:NgCli`: Telescope dropdown of ng commands (serve, build, test, generate…, add, …).
- `:NgCli <args>`: run any ng arguments directly, with completion.
- `:NgGenerate [schematic]`: `ng generate` in the current folder.
- `:NgTest`: open the current file's `.spec.ts` with a tree of its `describe`/`it` blocks; `<CR>` runs `ng test` for the block under the cursor.
- `:NgRelated`: jump between a component's files in a new tab: `[1] ts  [2] html  [3] test  [4] style` (the current file and missing ones are skipped).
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
  cmd = { "NgCli", "NgGenerate", "NgTest", "NgRelated" },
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

## Related files (`:NgRelated`)

Run `:NgRelated` in a component file to pick (with `vim.ui.select`) a file to open in a new tab:

| Label | File |
|---|---|
| `1` | `.ts` |
| `2` | `.html` |
| `3` | `.spec.ts` |
| `4` | style (`.scss`, `.sass`, `.less`, `.css`) |

The number of the file you are in is not shown, and neither is a file that doesn't exist. From `foo.component.html` you get `[1] ts  [3] test  [4] style`. `<Esc>` cancels.

Files are matched with Angular's naming: the same name next to the current file (`user-list.component.*`, or `user-list.*` in Angular 20+), then `templateUrl` / `styleUrl(s)` in the component, then a file named after the folder (`user-list/user-list[.component].*`).

No key is mapped by default. To add one:

```lua
vim.keymap.set("n", "<A-@>", "<cmd>NgRelated<cr>", { desc = "Angular: related files" })
```

## Spec test tree (`:NgTest`)

From `foo.component.ts` (or its `.html` / `.scss`), `:NgTest` opens `foo.component.spec.ts` and a right-side **nui.tree** of its nested `describe` / `it` blocks. If you were already in the spec, the block under your cursor is preselected. The tree refreshes when you save the spec. Needs nui.nvim.

| Key | Action |
|---|---|
| `<CR>` | Run `ng test` for the block under the cursor |
| `a` | Run the whole spec file |
| `o` / `<Tab>` | Jump to the block in the spec |
| `l` / `h` | Expand / collapse |
| `r` | Refresh |
| `q` | Close |

Runs are `ng test <project> --include <spec> --watch=false` in a reused terminal split, the same height as the `ng generate` output (`output.size`); a run still in progress is stopped first. The builder is read from `angular.json`:

- `@angular/build:unit-test` (vitest): `--filter "^Describe chain test name$"` is added, so only that block runs.
- Karma (or others): Karma has no test-name filter, so the whole spec file runs and a warning is shown once.

In the test output terminal, press `<CR>` (normal mode) on a test line (`✓` / `×`), a suite, a `FAIL … > … >` line or a spec stack frame (`src/…/x.spec.ts:42:10`) to open the spec at that `it(…)` / line.

## Options (defaults)

```lua
{
  runner = nil,                 -- "job" | "terminal" to force one
  picker = "telescope",         -- or "select"
  terminal = { position = "botright", size = 15 },
  output = { size = 10, auto_close = false },
  generate = { extra_args = { "--defaults" }, open_after = true },
  test = { width = 45, watch = false, extra_args = {} },
}
```

The ng executable is picked in this order: `<root>/node_modules/.bin/ng`, then global `ng`, then `npx ng`.
