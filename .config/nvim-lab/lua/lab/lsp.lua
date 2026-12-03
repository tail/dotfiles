local servers = { 'pyright', 'ruff', 'gopls', 'tsc', 'oxlint', 'oxfmt', 'biome', 'eslint' }
local group = vim.api.nvim_create_augroup('nvim-lab.lsp', { clear = true })

vim.api.nvim_create_autocmd('CursorHold', {
    group = group,
    desc = 'Show diagnostics for the current line',
    callback = function(event)
        -- Leave documentation opened with K on screen until the cursor moves.
        local preview = vim.b[event.buf].lsp_floating_preview
        if vim.bo[event.buf].buftype ~= '' or (preview and vim.api.nvim_win_is_valid(preview)) then
            return
        end
        vim.diagnostic.open_float({
            bufnr = event.buf,
            scope = 'line',
            focusable = false,
            border = 'rounded',
            source = true,
            close_events = { 'CursorMoved', 'InsertEnter', 'WinLeave' },
        })
    end,
})

-- Wait for a filename so each server uses the right project's settings and virtualenv.
local function named_root(server)
    return function(buf, on_dir)
        local file = vim.api.nvim_buf_get_name(buf)
        if file ~= '' then
            local markers = vim.lsp.config[server].root_markers or {}
            on_dir(vim.fs.root(buf, markers) or vim.fs.dirname(file))
        end
    end
end

local function find_python(root_dir)
    local candidates = {}
    if vim.env.VIRTUAL_ENV and vim.env.VIRTUAL_ENV ~= '' then
        candidates[#candidates + 1] = vim.env.VIRTUAL_ENV
    end
    if vim.env.UV_PROJECT_ENVIRONMENT and vim.env.UV_PROJECT_ENVIRONMENT ~= '' then
        local uv_env = vim.env.UV_PROJECT_ENVIRONMENT
        if vim.startswith(uv_env, '/') then
            candidates[#candidates + 1] = uv_env
        elseif root_dir then
            candidates[#candidates + 1] = vim.fs.joinpath(root_dir, uv_env)
        end
    end
    if root_dir then
        local venv = vim.fs.find('.venv', {
            path = root_dir,
            upward = true,
            type = 'directory',
            stop = vim.env.HOME,
        })[1]
        if venv then
            candidates[#candidates + 1] = venv
        end
    end
    for _, venv in ipairs(candidates) do
        local python = vim.fs.joinpath(venv, 'bin', 'python')
        if vim.fn.executable(python) == 1 then
            return python
        end
    end
end

local pyright_on_attach = vim.lsp.config.pyright.on_attach

vim.lsp.config('*', { capabilities = require('blink.cmp').get_lsp_capabilities() })
vim.lsp.config('pyright', {
    root_dir = named_root('pyright'),
    settings = {
        pyright = { disableOrganizeImports = true },
        -- Match Pylance's default: keep imports/undefined checks and IDE features
        -- without noisy type errors unless the repo configures pyrightconfig.json / [tool.pyright].
        python = { analysis = { typeCheckingMode = 'off' } },
    },
    on_attach = function(client, buf)
        if type(pyright_on_attach) == 'function' then
            pyright_on_attach(client, buf)
        elseif type(pyright_on_attach) == 'table' then
            for _, cb in ipairs(pyright_on_attach) do
                cb(client, buf)
            end
        end
        -- nvim-lspconfig registers this command even when the Pyright feature is disabled.
        pcall(vim.api.nvim_buf_del_user_command, buf, 'LspPyrightOrganizeImports')
    end,
    before_init = function(_, config)
        local python = find_python(config.root_dir)
        if python then
            -- Mutate config.settings in place: vim.lsp.Client holds a reference to it in client.settings.
            config.settings.python = config.settings.python or {}
            config.settings.python.pythonPath = python
        end
    end,
})
vim.lsp.config('ruff', {
    root_dir = named_root('ruff'),
    on_attach = function(client, buf)
        client.server_capabilities.hoverProvider = false
        local function action(name, kind, desc)
            vim.api.nvim_buf_create_user_command(buf, name, function()
                vim.lsp.buf.code_action({ context = { only = { kind } }, apply = true })
            end, { desc = desc })
        end
        action('LspRuffOrganizeImports', 'source.organizeImports.ruff', 'Sort and group Python imports')
        action('LspRuffFixAll', 'source.fixAll.ruff', 'Apply Ruff fixes to this file')
    end,
})
-- Only attach oxlint in repos that configure it, matching biome/eslint/oxfmt.
vim.lsp.config('oxlint', { workspace_required = true })

vim.api.nvim_create_autocmd({ 'BufFilePost', 'BufWritePost' }, {
    group = group,
    desc = 'Attach LSP once an untitled buffer gets a filename',
    callback = function(event)
        if vim.bo[event.buf].buftype == ''
            and vim.api.nvim_buf_get_name(event.buf) ~= ''
            and #vim.lsp.get_clients({ bufnr = event.buf }) == 0
            and vim.fn.exists('#nvim.lsp.enable') == 1
        then
            vim.api.nvim_exec_autocmds('FileType', { group = 'nvim.lsp.enable', buffer = event.buf })
        end
    end,
})

vim.api.nvim_create_autocmd('LspAttach', {
    group = group,
    callback = function(event)
        vim.api.nvim_buf_create_user_command(event.buf, 'LspCodeActions', function()
            vim.lsp.buf.code_action()
        end, { desc = 'Browse LSP actions at the cursor' })
        vim.api.nvim_buf_create_user_command(event.buf, 'Format', function()
            vim.lsp.buf.format({ bufnr = event.buf })
        end, { desc = 'Format buffer with LSP' })
        -- Neovim 0.12 supplies K (hover), gra (code actions), grn (rename),
        -- grr (references), gri (implementation), and grt (type definition).
        vim.keymap.set('n', 'gd', vim.lsp.buf.definition, { buffer = event.buf, desc = 'Go to definition' })
    end,
})

require('mason').setup()
require('mason-lspconfig').setup({ ensure_installed = servers, automatic_enable = servers })
