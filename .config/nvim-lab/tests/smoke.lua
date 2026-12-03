-- From the profile directory, run nvim -l tests/smoke.lua.
local source = vim.fs.dirname(vim.fs.dirname(assert(vim.uv.fs_realpath(arg[0]))))
-- macOS exposes /var and /private/var for the same directory; resolve before comparing paths.
local tmp = vim.fn.resolve(vim.fn.tempname())
local project = tmp .. '/project'
local editing_file = project .. '/editing.py'
local profile = tmp .. '/checkout'
local venv_python = project .. '/.venv/bin/python'
local child

local function run(args)
    local result = vim.system(args, { text = true }):wait()
    assert(result.code == 0, table.concat(args, ' ') .. '\n' .. result.stderr)
end

local function start_editor()
    vim.fn.mkdir(project .. '/subdir', 'p')
    vim.fn.mkdir(tmp .. '/outside', 'p')
    local python3 = vim.fn.exepath('python3')
    assert(python3 ~= '', 'python3 is required for the smoke test')
    run({ python3, '-m', 'venv', '--without-pip', project .. '/.venv' })
    local site_packages = vim.fn.glob(project .. '/.venv/lib/python*/site-packages')
    assert(site_packages ~= '', 'could not locate venv site-packages')
    vim.fn.writefile({ 'def from_venv() -> str:', '    return "ok"' }, site_packages .. '/venv_only_pkg.py')
    vim.fn.writefile({ 'import sys', 'import os', '', 'print(os.name, sys.version)' }, project .. '/example.py')
    vim.fn.writefile({ 'import math', 'from helpers import greeting', '', 'print(greeting())' }, editing_file)
    vim.fn.writefile({ 'def greeting():', '    return "hello"' }, project .. '/helpers.py')
    vim.fn.writefile({ '[tool.ruff]' }, project .. '/pyproject.toml')
    vim.fn.writefile({}, project .. '/Ruff-notes.txt')
    vim.fn.writefile({}, project .. '/untracked.txt')
    vim.fn.writefile({}, tmp .. '/outside/standalone.txt')
    run({ 'git', 'init', '-q', project })
    run({ 'git', '-C', project, 'add', '-f', 'example.py', 'pyproject.toml', 'Ruff-notes.txt' })

    -- vim.pack can write its lockfile. Run the launcher from a disposable checkout.
    vim.fn.mkdir(profile .. '/usr/bin', 'p')
    vim.fn.mkdir(profile .. '/.config', 'p')
    run({ 'cp', source .. '/../../usr/bin/nvim-lab', profile .. '/usr/bin/' })
    run({ 'cp', '-R', source, profile .. '/.config/' })
    local env = {
        XDG_CONFIG_HOME = tmp .. '/config', XDG_DATA_HOME = tmp .. '/data',
        XDG_STATE_HOME = tmp .. '/state', XDG_CACHE_HOME = tmp .. '/cache',
        XDG_RUNTIME_DIR = tmp .. '/run',
        VIRTUAL_ENV = '',
    }
    vim.fn.mkdir(env.XDG_RUNTIME_DIR, 'p', 448) -- 0700
    -- Seed a private copy when available. A fresh profile uses the normal installers.
    local installed = (vim.env.XDG_DATA_HOME or (vim.env.HOME .. '/.local/share')) .. '/nvim-lab'
    vim.fn.mkdir(env.XDG_DATA_HOME .. '/nvim-lab', 'p')
    for _, dir in ipairs({ 'site', 'mason' }) do
        if vim.fn.isdirectory(installed .. '/' .. dir) == 1 then
            run({ 'cp', '-a', installed .. '/' .. dir, env.XDG_DATA_HOME .. '/nvim-lab/' })
        end
    end
    -- An embedded test has nobody to dismiss a hit-enter prompt. Keep errors in :messages.
    child = vim.fn.jobstart({
        profile .. '/usr/bin/nvim-lab', '--embed', '--cmd', 'set nomore messagesopt=wait:0,history:500', '../example.py',
    }, {
        cwd = project .. '/subdir', env = env, rpc = true,
    })
    assert(child > 0, 'could not start nvim-lab')
    vim.rpcrequest(child, 'nvim_ui_attach', 100, 32, { rgb = true })
end

local function evaluate(code, ...)
    return vim.rpcrequest(child, 'nvim_exec_lua', code, { ... })
end

local function press(keys)
    vim.rpcrequest(child, 'nvim_input', keys)
end

local function expect(description, predicate, timeout)
    assert(vim.wait(timeout or 5000, predicate, 25), 'Timed out waiting for ' .. description)
end

local function edit(path)
    evaluate('vim.cmd.edit({ args = { vim.fn.fnameescape(...) }, bang = true })', path)
end

local function picker()
    return evaluate([[
        if vim.bo.filetype ~= 'TelescopePrompt' then return {} end
        local picker = require('telescope.actions.state').get_current_picker(vim.api.nvim_get_current_buf())
        if not picker or not picker.manager then return {} end
        local entries = {}
        for entry in picker.manager:iter() do
            local value = entry.value
            entries[#entries + 1] = type(value) == 'table' and value.name or value
        end
        table.sort(entries)
        local selected = picker:get_selection()
        return { entries = entries, row = picker:get_selection_row(), mode = vim.fn.mode(),
            selected = selected and (type(selected.value) == 'table' and selected.value.name or selected.value) }
    ]])
end

local function expect_entries(names)
    expect(table.concat(names, ', ') .. ' in the picker', function()
        local current = picker()
        return current.mode == 'i' and vim.deep_equal(current.entries, names)
            and vim.list_contains(names, current.selected)
    end)
end

local function check_navigation()
    local row = picker().row
    press('<C-k>')
    expect('Ctrl-K to move up', function() return picker().row == row - 1 end)
    press('<C-j>')
    expect('Ctrl-J to move down', function() return picker().row == row end)
end

local function expect_ruff_commands()
    expect('both Ruff commands in the command picker', function()
        local current = picker()
        return current.mode == 'i' and current.selected ~= nil
            and vim.list_contains(current.entries, 'LspRuffFixAll')
            and vim.list_contains(current.entries, 'LspRuffOrganizeImports')
    end)
end

local function accept_snippet(prefix)
    press(prefix)
    expect(prefix .. ' in the completion menu', function()
        return evaluate([[
            local cmp = require('blink.cmp')
            if not cmp.is_menu_visible() then return false end
            local item = cmp.get_selected_item() or cmp.get_items()[1]
            return item and item.label == ...
        ]], prefix) == true
    end)
    press('<C-y>')
end

local passed = 0
local current_check = 'Start nvim-lab'

local function check(name, action)
    current_check = name
    action()
    local editor_error = evaluate('return vim.v.errmsg')
    assert(editor_error == '', editor_error)
    passed = passed + 1
    io.stdout:write('PASS  ', name, '\n')
    io.stdout:flush()
end

local function test()
    start_editor()

    check('The launcher isolates config, plugins, state and cache under nvim-lab', function()
        local paths = evaluate([[
            local resolve = vim.fn.resolve
            return { resolve(vim.fn.stdpath('config')), resolve(vim.fn.stdpath('data')),
                resolve(vim.fn.stdpath('state')), resolve(vim.fn.stdpath('cache')) }
        ]])
        local expected = {
            profile .. '/.config/nvim-lab', tmp .. '/data/nvim-lab',
            tmp .. '/state/nvim-lab', tmp .. '/cache/nvim-lab',
        }
        assert(vim.deep_equal(paths, expected), vim.inspect({ actual = paths, expected = expected }))
    end)

    check('Pyright and Ruff attach, resolve .venv, and expose only Ruff import commands', function()
        expect('Pyright and Ruff to attach to example.py', function()
            return evaluate([[
                return #vim.lsp.get_clients({ bufnr = 0, name = 'pyright' }) == 1
                    and #vim.lsp.get_clients({ bufnr = 0, name = 'ruff' }) == 1
                    and vim.fn.exists(':LspRuffOrganizeImports') == 2
                    and vim.fn.exists(':Format') == 2
            ]])
        end, 120000)
        assert(evaluate([[return vim.fn.exists(':LspPyrightOrganizeImports') == 0]]),
            'the disabled Pyright import command is still visible')
        local pyright_python = evaluate([[
            return vim.lsp.get_clients({ bufnr = 0, name = 'pyright' })[1].settings.python
        ]])
        assert(pyright_python.pythonPath == venv_python,
            vim.inspect({ actual = pyright_python.pythonPath, expected = venv_python }))
        assert(pyright_python.analysis and pyright_python.analysis.typeCheckingMode == 'off',
            vim.inspect(pyright_python))

        local venv_check = project .. '/venv_import.py'
        vim.fn.writefile({
            'import venv_only_pkg',
            '',
            'class FakeDoc:',
            '    def __getitem__(self, i: int) -> int:',
            '        return i',
            '',
            'print(venv_only_pkg.from_venv(), list(enumerate(FakeDoc())), missing_name)',
        }, venv_check)
        edit(venv_check)
        expect('Pyright to resolve an import installed only in .venv', function()
            return evaluate([[
                local client = vim.lsp.get_clients({ bufnr = 0, name = 'pyright' })[1]
                if not client then return false end
                vim.api.nvim_win_set_cursor(0, { 1, 8 })
                local res = client:request_sync('textDocument/definition',
                    vim.lsp.util.make_position_params(0, client.offset_encoding), 1000, 0)
                if not res or not res.result or #res.result == 0 then return false end
                local target = vim.uri_to_fname(res.result[1].targetUri or res.result[1].uri)
                return target:find('/.venv/', 1, true) ~= nil and target:find('venv_only_pkg.py', 1, true) ~= nil
            ]]) == true
        end)
        expect('Pyright to report only undefined names and skip reportArgumentType in off mode', function()
            return evaluate([[
                local codes = {}
                for _, d in ipairs(vim.diagnostic.get(0)) do
                    if d.source == 'Pyright' then codes[#codes + 1] = d.code end
                end
                return vim.deep_equal(codes, { 'reportUndefinedVariable' })
            ]])
        end)
        edit(project .. '/example.py')
    end)

    check('Untitled Python buffers wait for a filename before attaching LSP', function()
        evaluate([[
            vim.cmd.enew()
            vim.bo.filetype = 'python'
        ]])
        assert(evaluate('return #vim.lsp.get_clients({ bufnr = 0 }) == 0'),
            'LSP attached before the untitled buffer had a filename')
        evaluate('vim.cmd.file(vim.fn.fnameescape(...))', project .. '/scratch.py')
        expect('Pyright and Ruff to attach after :file', function()
            return evaluate([[
                return #vim.lsp.get_clients({ bufnr = 0, name = 'pyright' }) == 1
                    and #vim.lsp.get_clients({ bufnr = 0, name = 'ruff' }) == 1
            ]])
        end)
        evaluate('vim.cmd.bdelete({ bang = true })')
    end)

    check('Alt-B and Alt-F move by word at the command prompt', function()
        press(':edit alpha/beta.py<M-b>')
        expect('Meta-B to move back to the start of py', function()
            return evaluate('return vim.fn.getcmdpos()') == #'edit alpha/beta.' + 1
        end)
        press('<M-f>')
        expect('Meta-F to move to the end of the path', function()
            return evaluate('return vim.fn.getcmdpos()') == #'edit alpha/beta.py' + 1
        end)
        press('<Esc>')
        expect('normal mode after closing the command line', function()
            return evaluate([[return vim.fn.mode() == 'n' and vim.fn.getcmdtype() == '']])
        end)
    end)

    check('Ctrl-P searches Git-tracked files, navigates in insert/normal mode, toggles to commands with Tab, and runs Ruff', function()
        vim.rpcrequest(child, 'nvim_set_current_dir', project .. '/subdir')
        edit(project .. '/example.py')
        press('<C-p>')
        expect_entries({ 'Ruff-notes.txt', 'example.py', 'pyproject.toml' })
        check_navigation()

        press('Ruff')
        expect_entries({ 'Ruff-notes.txt' })
        press('<Tab>')
        expect_ruff_commands()

        press('<Esc>')
        expect('the command picker to enter normal mode', function() return picker().mode == 'n' end)
        check_navigation()

        press('<Tab>')
        expect_entries({ 'Ruff-notes.txt' })
        press('<Tab>')
        expect_ruff_commands()

        press('Organize')
        expect_entries({ 'LspRuffOrganizeImports' })
        press('<CR>')
        expect('Ruff to sort the imports in the original buffer', function()
            return evaluate([[
                return vim.fn.expand('%:p') == ... and vim.deep_equal(
                    vim.api.nvim_buf_get_lines(0, 0, -1, false),
                    { 'import os', 'import sys', '', 'print(os.name, sys.version)' })
            ]], project .. '/example.py')
        end)
    end)

    check('Ctrl-P finds and opens a file outside Git', function()
        vim.rpcrequest(child, 'nvim_set_current_dir', tmp .. '/outside')
        press('<C-p>')
        expect_entries({ 'standalone.txt' })
        press('<CR>')
        expect('Enter to open standalone.txt', function()
            return evaluate([[return vim.fn.expand('%:p')]]) == tmp .. '/outside/standalone.txt'
        end)
    end)

    check('F3 opens Neo-tree from normal and insert mode and returns to the file', function()
        vim.rpcrequest(child, 'nvim_set_current_dir', tmp .. '/outside')
        edit(tmp .. '/outside/standalone.txt')
        for _, keys in ipairs({ '<F3>', 'i<F3>' }) do
            press(keys)
            expect('Neo-tree to list standalone.txt', function()
                return evaluate([[
                    if vim.bo.filetype ~= 'neo-tree' then return false end
                    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
                    return table.concat(lines, '\n'):find('standalone.txt', 1, true) ~= nil
                ]])
            end)
            press('<F3>')
            expect('the tree to close and restore the original file', function()
                return evaluate([[return vim.fn.expand('%:p') == ... and vim.fn.winnr('$') == 1]],
                    tmp .. '/outside/standalone.txt')
            end)
        end
    end)

    check('gd jumps to a Python definition, Ctrl-O jumps back, and gr* defaults are intact', function()
        edit(editing_file)
        expect('Pyright to attach to editing.py', function()
            return evaluate([[return #vim.lsp.get_clients({ bufnr = 0, name = 'pyright' }) == 1]])
        end)
        assert(evaluate([[return vim.fn.maparg('gr', 'n') == '' and vim.fn.maparg('grr', 'n') ~= '']]),
            'expected no buffer-local gr conflict with Neovim gr* defaults')
        press('G0fg') -- Place the cursor on greeting() in print(greeting()).
        expect('the cursor to reach the call site', function()
            return evaluate([[return vim.fn.expand('<cword>') == 'greeting']])
        end)
        press('gd')
        expect('the definition in helpers.py', function()
            return evaluate([[return vim.fn.expand('%:p') == ... and vim.fn.getline('.') == 'def greeting():']],
                project .. '/helpers.py')
        end)
        press('<C-o>')
        expect('the original call site', function()
            return evaluate([[return vim.fn.expand('%:p') == ... and vim.fn.expand('<cword>') == 'greeting']],
                editing_file)
        end)
    end)

    check(':Format formats a Python buffer via LSP', function()
        local unformatted = project .. '/format_me.py'
        vim.fn.writefile({ 'x=1+2' }, unformatted)
        edit(unformatted)
        expect('Ruff to attach and provide :Format', function()
            return evaluate([[
                local ruff = vim.lsp.get_clients({ bufnr = 0, name = 'ruff' })[1]
                return ruff ~= nil and ruff:supports_method('textDocument/formatting') and vim.fn.exists(':Format') == 2
            ]])
        end)
        evaluate('vim.cmd.Format()')
        expect('Ruff to format the buffer', function()
            return evaluate([[return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'x = 1 + 2' })]])
        end)
    end)

    check('gopls attaches to Go files with tab indentation and formats with :Format', function()
        local go_dir = tmp .. '/goapp'
        vim.fn.mkdir(go_dir, 'p')
        vim.fn.writefile({ 'module example.com/app', '', 'go 1.22' }, go_dir .. '/go.mod')
        vim.fn.writefile({ 'package main', 'func main(){println(1+2)}' }, go_dir .. '/main.go')
        edit(go_dir .. '/main.go')
        expect('gopls to attach to main.go', function()
            return evaluate([[return #vim.lsp.get_clients({ bufnr = 0, name = 'gopls' }) == 1]])
        end, 30000)
        assert(evaluate('return vim.bo.expandtab == false'), 'expected Go buffers to use tabs')
        evaluate('vim.cmd.Format()')
        expect('gopls to format main.go', function()
            return evaluate([[
                return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false),
                    { 'package main', '', 'func main() { println(1 + 2) }' })
            ]])
        end)
    end)

    check('tsc attaches to TypeScript with 2-space indent, and linters attach only when configured', function()
        local ts_plain = tmp .. '/ts_plain'
        vim.fn.mkdir(ts_plain, 'p')
        vim.fn.writefile({ '{}' }, ts_plain .. '/package.json')
        vim.fn.writefile({ '{}' }, ts_plain .. '/tsconfig.json')
        vim.fn.writefile({ 'const x: number = "oops";' }, ts_plain .. '/index.ts')
        edit(ts_plain .. '/index.ts')
        expect('tsc to attach and report the type error', function()
            return evaluate([[
                local clients = vim.tbl_map(function(c) return c.name end, vim.lsp.get_clients({ bufnr = 0 }))
                return vim.deep_equal(clients, { 'tsc' }) and #vim.diagnostic.get(0) > 0
            ]])
        end, 30000)
        assert(evaluate('return vim.bo.shiftwidth == 2 and vim.bo.softtabstop == 2'),
            'expected TypeScript buffers to use 2-space indentation')

        local ts_ox = tmp .. '/ts_ox'
        vim.fn.mkdir(ts_ox, 'p')
        vim.fn.writefile({ '{}' }, ts_ox .. '/package.json')
        vim.fn.writefile({ '{}' }, ts_ox .. '/tsconfig.json')
        vim.fn.writefile({ '{}' }, ts_ox .. '/.oxlintrc.json')
        vim.fn.writefile({ 'const y: number = 1;' }, ts_ox .. '/index.ts')
        edit(ts_ox .. '/index.ts')
        expect('tsc and oxlint to attach when .oxlintrc.json is present', function()
            return evaluate([[
                local clients = vim.tbl_map(function(c) return c.name end, vim.lsp.get_clients({ bufnr = 0 }))
                table.sort(clients)
                return vim.deep_equal(clients, { 'oxlint', 'tsc' })
            ]])
        end, 30000)
    end)

    check('The current line number alone is highlighted and mouse input is disabled', function()
        edit(editing_file)
        assert(evaluate([[return vim.wo.number and vim.wo.cursorline and vim.wo.cursorlineopt == 'number']]),
            'expected a highlighted line number in the Python window')
        assert(evaluate([[return vim.o.mouse == '']]), 'expected mouse input to be disabled')
    end)

    check('Pausing the text cursor shows a Ruff warning and moving dismisses it', function()
        edit(editing_file)
        local warning
        expect('Ruff to report the unused import', function()
            warning = evaluate([[
                for _, diagnostic in ipairs(vim.diagnostic.get(0, { lnum = 0 })) do
                    if diagnostic.code == 'F401' then return vim.split(diagnostic.message, '\n')[1] end
                end
            ]])
            return type(warning) == 'string'
        end)
        press('gg')
        local popup
        expect('the warning text to appear in a diagnostic popup', function()
            popup = evaluate([[
                local win = vim.b.lsp_floating_preview
                if win and vim.api.nvim_win_is_valid(win) then
                    local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
                    if table.concat(lines, '\n'):find(..., 1, true) then return win end
                end
            ]], warning)
            return type(popup) == 'number'
        end)
        press('j')
        expect('moving to the next line to close the popup', function()
            return evaluate([[return vim.fn.line('.') == 2 and not vim.api.nvim_win_is_valid(...)]], popup)
        end)
    end)

    check('Ctrl-Y expands the Python ifmain snippet and its placeholder accepts edits', function()
        edit(editing_file)
        press('Go')
        accept_snippet('ifmain')
        expect('the expanded main guard and selected main() placeholder', function()
            return evaluate([[
                return vim.snippet.active() and vim.fn.mode() == 's'
                    and vim.fn.getline(vim.fn.line('$') - 1) == 'if __name__ == "__main__":'
                    and vim.trim(vim.fn.getline('$')) == 'main()'
            ]])
        end)
        press('greeting()<Tab>')
        expect('Tab to leave the edited snippet', function()
            return evaluate([[return not vim.snippet.active() and vim.trim(vim.fn.getline('$')) == 'greeting()']])
        end)
        press('<Esc>')
    end)

    check('Tab and Shift-Tab move between Python function snippet placeholders', function()
        edit(editing_file)
        press('ggO')
        accept_snippet('deft')
        expect('the function name placeholder', function()
            return evaluate([[return vim.fn.mode() == 's' and vim.fn.getline('.') == 'def fname() -> None:']])
        end)
        press('hello<Tab>')
        expect('the empty argument placeholder', function()
            return evaluate([[return vim.fn.mode() == 'i' and vim.fn.col('.') == #'def hello(' + 1]])
        end)
        press('name<S-Tab>')
        expect('Shift-Tab to reselect the function name', function()
            return evaluate([[return vim.fn.mode() == 's' and vim.fn.expand('<cword>') == 'hello']])
        end)
        press('welcome<Esc>')
        expect('editing the previous placeholder to preserve the argument', function()
            return evaluate([[return vim.fn.mode() == 'n' and vim.fn.getline('.') == 'def welcome(name) -> None:']])
        end)
    end)

    check('The statusline is global and Alt-[ and Alt-] switch real tabs', function()
        edit(editing_file)
        assert(evaluate('return vim.o.laststatus == 3 and vim.o.showtabline == 1'),
            'expected one global statusline and a tab bar only for multiple tabs')
        evaluate('vim.cmd.tabedit(vim.fn.fnameescape(...))', project .. '/pyproject.toml')
        expect('the tab bar to show the two tab files and omit hidden buffers', function()
            return evaluate([[
                local bar = vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str
                return bar:find('editing.py', 1, true) and bar:find('pyproject.toml', 1, true)
                    and not bar:find('standalone.txt', 1, true)
            ]]) == true
        end)
        press('<A-[>')
        expect('Alt-[ to return to the Python tab', function()
            return evaluate([[return vim.fn.expand('%:p') == ...]], editing_file)
        end)
        press('<A-]>')
        expect('Alt-] to switch to the TOML tab', function()
            return evaluate([[return vim.fn.expand('%:p') == ...]], project .. '/pyproject.toml')
        end)
    end)
end

local ok, err = xpcall(test, debug.traceback)
if not ok then io.stderr:write('FAIL  ', current_check, '\n') end
if child and child > 0 and vim.fn.jobwait({ child }, 0)[1] == -1 then
    if not ok then
        local available, state = pcall(evaluate, [[
            return { mode = vim.fn.mode(), filetype = vim.bo.filetype,
                buffer = vim.api.nvim_buf_get_name(0), cwd = vim.fn.getcwd() }
        ]])
        if available then
            local has_picker, current = pcall(picker)
            if has_picker and current.entries then
                state.results = #current.entries
                state.entries = vim.list_slice(current.entries, 1, 10)
            end
            io.stderr:write('Editor state: ', vim.inspect(state), '\n')
        end
        local has_messages, messages = pcall(evaluate, [[return vim.fn.execute('messages')]])
        if has_messages and messages ~= '' then io.stderr:write(messages, '\n') end
    end
    vim.rpcnotify(child, 'nvim_command', 'qa!')
    if vim.fn.jobwait({ child }, 1000)[1] == -1 then vim.fn.jobstop(child) end
end
vim.fn.delete(tmp, 'rf')
if not ok then
    io.stderr:write(err, '\n')
    vim.cmd('cquit! 1')
end
io.stdout:write(('%d checks passed\n'):format(passed))
