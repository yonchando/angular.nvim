-- Find the spec file for a source file, and parse its describe/it blocks.
local M = {}

---@class AngularSpecNode
---@field kind "describe"|"it"
---@field name string
---@field lnum integer 1-based start line
---@field end_lnum? integer 1-based end line (nil with the regex fallback)
---@field full_name string ancestor names + own name, space separated (vitest full test name)
---@field children AngularSpecNode[]

local DESCRIBE = { describe = true, fdescribe = true, xdescribe = true, suite = true }
local IT = { it = true, fit = true, xit = true, test = true }

--- Spec path for `path`: itself if already a spec, else `<name>.spec.ts` next to it.
---@param path string
---@return string|nil
function M.spec_for(path)
    if path == '' then
        return nil
    end
    local spec = path:match('%.spec%.ts$') and path or (path:gsub('%.[^./]+$', '') .. '.spec.ts')
    if vim.uv.fs_stat(spec) then
        return spec
    end
    return nil
end

local function kind_of(base)
    if DESCRIBE[base] then
        return 'describe'
    elseif IT[base] then
        return 'it'
    end
end

local function new_node(kind, name, lnum, end_lnum, parent_name)
    return {
        kind = kind,
        name = name,
        lnum = lnum,
        end_lnum = end_lnum,
        full_name = parent_name ~= '' and (parent_name .. ' ' .. name) or name,
        children = {},
    }
end

-- Treesitter ------------------------------------------------------------------

--- Test kind + name if `call` is describe(...)/it(...)/it.only(...)/it.each(t)(...).
local function ts_test_call(call, bufnr)
    local callee = call:field('function')[1]
    if not callee then
        return
    end
    if callee:type() == 'call_expression' then -- it.each(table)("name", fn)
        callee = callee:field('function')[1]
        if not callee then
            return
        end
    end
    local base = vim.treesitter.get_node_text(callee, bufnr):match('^[%w_]+')
    local kind = base and kind_of(base)
    if not kind then
        return
    end
    local args = call:field('arguments')[1]
    local first = args and args:named_child(0)
    if not first or (first:type() ~= 'string' and first:type() ~= 'template_string') then
        return
    end
    local text = vim.treesitter.get_node_text(first, bufnr)
    return kind, text:sub(2, -2), args
end

local function ts_walk(tsnode, bufnr, list, parent_name)
    for child in tsnode:iter_children() do
        if child:named() then
            local kind, name, args
            if child:type() == 'call_expression' then
                kind, name, args = ts_test_call(child, bufnr)
            end
            if kind then
                local srow, _, erow = child:range()
                local node = new_node(kind, name, srow + 1, erow + 1, parent_name)
                list[#list + 1] = node
                if kind == 'describe' then
                    ts_walk(args, bufnr, node.children, node.full_name)
                end
            else
                ts_walk(child, bufnr, list, parent_name)
            end
        end
    end
end

local function parse_ts(bufnr)
    local ok, parser = pcall(vim.treesitter.get_parser, bufnr, 'typescript')
    if not ok or not parser then
        return nil
    end
    local tree = parser:parse()[1]
    if not tree then
        return nil
    end
    local nodes = {}
    ts_walk(tree:root(), bufnr, nodes, '')
    return nodes
end

-- Regex fallback (nesting by indentation) ---------------------------------------

local function parse_regex(bufnr)
    local nodes = {}
    local stack = {} -- { indent, node }
    for lnum, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
        local indent, callee, quote = line:match('^(%s*)([%w_%.]+)%s*%(%s*([\'"`])')
        local kind = callee and kind_of(callee:match('^[%w_]+'))
        if kind then
            local name = line:match('%(%s*' .. quote .. '(.-)' .. quote)
            if name then
                while #stack > 0 and stack[#stack].indent >= #indent do
                    table.remove(stack)
                end
                local parent = stack[#stack]
                local node = new_node(kind, name, lnum, nil, parent and parent.node.full_name or '')
                table.insert(parent and parent.node.children or nodes, node)
                if kind == 'describe' then
                    stack[#stack + 1] = { indent = #indent, node = node }
                end
            end
        end
    end
    return nodes
end

--- Parse describe/it blocks of a spec buffer into a nested list.
---@param bufnr integer
---@return AngularSpecNode[]
function M.parse(bufnr)
    return parse_ts(bufnr) or parse_regex(bufnr)
end

--- Escape a string for use in a JavaScript RegExp.
---@param s string
function M.regex_escape(s)
    return (s:gsub('[%^%$%.%*%+%?%(%)%[%]{}|\\/]', '\\%0'))
end

---@param s string
function M.squash(s)
    return vim.trim((s:gsub('%s+', ' ')))
end
local squash = M.squash

--- Lua pattern for a test name; runtime-filled parts (%s, ${…}) match anything.
local function lua_name_pattern(name)
    local marked = squash(name):gsub('%%[sdifjoOp#]', '\0'):gsub('%${.-}', '\0')
    local parts = vim.split(marked, '\0', { plain = true })
    for i, p in ipairs(parts) do
        parts[i] = vim.pesc(p)
    end
    return table.concat(parts, '.-')
end

-- Lexicographic compare of score tuples.
local function better(a, b)
    for i = 1, #a do
        if a[i] ~= b[i] then
            return a[i] > b[i]
        end
    end
    return false
end

--- The node whose name appears in `text` (a line of test output).
--- Prefers `it` over `describe`, then the longest name, then the node with the
--- most ancestor names also in the text (for `FAIL … > A > B > name` lines).
---@param nodes AngularSpecNode[]
---@param text string
---@return AngularSpecNode|nil node
---@return integer|nil start where the name starts in the whitespace-squashed text
function M.find_by_text(nodes, text)
    text = squash(text)
    local best, best_score, best_start
    local function visit(list, ancestors)
        for _, n in ipairs(list) do
            local s, e = text:find(lua_name_pattern(n.name))
            if s and n.name ~= '' then
                local hits = 0
                for _, a in ipairs(ancestors) do
                    if text:find(squash(a), 1, true) then
                        hits = hits + 1
                    end
                end
                local score = { n.kind == 'it' and 1 or 0, e - s + 1, hits }
                if not best_score or better(score, best_score) then
                    best, best_score, best_start = n, score, s
                end
            end
            local next_ancestors = vim.list_extend(vim.deepcopy(ancestors), { n.name })
            visit(n.children, next_ancestors)
        end
    end
    visit(nodes, {})
    return best, best_start
end

--- RegExp matching a test's full name. Parts filled in at runtime
--- (`it.each` placeholders like %s, template `${…}`) become `.+`.
---@param full_name string
function M.name_pattern(full_name)
    local marked = full_name:gsub('%%[sdifjoOp#]', '\0'):gsub('%${.-}', '\0')
    local parts = vim.split(marked, '\0', { plain = true })
    return table.concat(vim.tbl_map(M.regex_escape, parts), '.+')
end

return M
