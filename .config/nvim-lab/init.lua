if vim.fn.has('nvim-0.12') == 0 then
    error('nvim-lab requires Neovim 0.12 or newer')
end

vim.g.mapleader = '\\'
vim.opt.number = true
vim.opt.cursorlineopt = 'number'
vim.opt.cursorline = true
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.tabstop = 4
vim.opt.scrolloff = 3
vim.opt.mouse = ''
vim.opt.wildignore:append({ '*.o', '*.obj', '*.bak', '*.exe', '*.pyc', '*.DS_Store', '*.db' })
vim.opt.updatetime = 300
vim.opt.termguicolors = true
vim.opt.background = 'dark'

local group = vim.api.nvim_create_augroup('nvim-lab', { clear = true })
vim.api.nvim_create_autocmd('FileType', {
    group = group,
    pattern = { 'yaml', 'json', 'jsonc', 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
    callback = function()
        vim.opt_local.shiftwidth = 2
        vim.opt_local.softtabstop = 2
    end,
})
vim.api.nvim_create_autocmd('FileType', {
    group = group,
    pattern = 'go',
    callback = function()
        vim.opt_local.expandtab = false
    end,
})

-- vim.pack installs these under this profile's data directory on first launch.
local function github(repo)
    return 'https://github.com/' .. repo
end

vim.pack.add({
    github('folke/tokyonight.nvim'),
    github('nvim-lualine/lualine.nvim'),
    github('nvim-lua/plenary.nvim'),
    github('nvim-telescope/telescope.nvim'),
    github('MunifTanjim/nui.nvim'),
    { src = github('nvim-neo-tree/neo-tree.nvim'), version = 'v3.x' },
    github('nvim-mini/mini.nvim'),
    github('mhinz/vim-grepper'),
    github('vim-utils/vim-husk'),
    github('tpope/vim-repeat'),
    github('tpope/vim-surround'),
    github('tpope/vim-fugitive'),
    github('sindrets/diffview.nvim'),
    { src = github('saghen/blink.cmp'), version = vim.version.range('1.*') },
    github('rafamadriz/friendly-snippets'),
    github('neovim/nvim-lspconfig'),
    github('mason-org/mason.nvim'),
    github('mason-org/mason-lspconfig.nvim'),
}, { confirm = false })

vim.cmd.colorscheme('tokyonight-night')
require('mini.icons').setup()
MiniIcons.mock_nvim_web_devicons()
require('lab.statusline')
require('neo-tree').setup({})
require('diffview').setup()

vim.g.grepper = { tools = { 'rg' } }
require('blink.cmp').setup({
    keymap = { preset = 'default' },
    fuzzy = { implementation = 'lua' },
    sources = { default = { 'lsp', 'path', 'snippets', 'buffer' } },
})

require('lab.keys')
require('lab.lsp')
