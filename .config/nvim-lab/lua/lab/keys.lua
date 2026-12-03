local map = vim.keymap.set
local pick = require('telescope.builtin')
local actions = require('telescope.actions')

local navigation = {
    ['<C-j>'] = actions.move_selection_next,
    ['<C-k>'] = actions.move_selection_previous,
}
require('telescope').setup({ defaults = { mappings = { i = navigation, n = navigation } } })

local function open_search(source, query)
    local next_source = source == 'Files' and 'Commands' or 'Files'
    local opts = {
        prompt_title = source .. '  (Tab → ' .. next_source .. ')',
        default_text = query,
        attach_mappings = function(prompt, bind)
            bind({ 'i', 'n' }, '<Tab>', function()
                local prefix = vim.fn.prompt_getprompt(prompt)
                local input = vim.api.nvim_get_current_line():sub(#prefix + 1)
                actions.close(prompt)
                open_search(next_source, input)
            end, { desc = 'Search ' .. next_source:lower() })
            return true
        end,
    }
    if source == 'Commands' then
        return pick.commands(opts)
    end
    if not pcall(pick.git_files, vim.tbl_extend('force', {}, opts)) then
        pick.find_files(vim.tbl_extend('force', opts, { hidden = true }))
    end
end
map('n', '<C-p>', function() open_search('Files') end, { desc = 'Find files or commands' })
map('n', '<C-Space>', pick.buffers, { desc = 'Find open buffers' })
map({ 'n', 'i' }, '<F3>', '<Esc><Cmd>Neotree toggle<CR>', { desc = 'Toggle file tree' })

map('i', 'jk', '<Esc>')
for _, dir in ipairs({ 'h', 'j', 'k' }) do
    map('n', '<C-' .. dir .. '>', '<C-w>' .. dir, { desc = 'Move to adjacent split' })
end
map('n', '<C-l>', '<C-w>l<Cmd>nohlsearch<CR><Cmd>redraw!<CR>', { desc = 'Move right and clear search' })
map('n', '<leader>z', function() require('mini.misc').zoom() end, { desc = 'Zoom or restore split' })
map('n', '<A-[>', '<Cmd>tabprevious<CR>', { desc = 'Previous tab' })
map('n', '<A-]>', '<Cmd>tabnext<CR>', { desc = 'Next tab' })
map('n', '<A-{>', '<Cmd>tabmove -1<CR>', { desc = 'Move tab left' })
map('n', '<A-}>', '<Cmd>tabmove +1<CR>', { desc = 'Move tab right' })

-- Visual * and # already search the entire selection in Neovim.
map('n', '<leader>x', 'gcc', { remap = true, desc = 'Toggle line comment' })
map('x', '<leader>x', 'gc', { remap = true, desc = 'Toggle selection comment' })
map('n', '<leader>W', [[<Cmd>keeppatterns %s/\s\+$//e<CR><Cmd>nohlsearch<CR>]], { desc = 'Strip trailing whitespace' })
map('n', ',u', '<Cmd>restart<CR>', { desc = 'Reload profile and restore session' })
for _, name in ipairs({ 'W', 'Q', 'Wq', 'WQ' }) do
    vim.api.nvim_create_user_command(name, name:lower() .. '<bang> <args>', {
        bang = true, nargs = '*', complete = 'file', bar = true,
    })
end

for _, key in ipairs({ '<leader>ag', '<leader>rg' }) do
    map('n', key, '<Cmd>Grepper -tool rg<CR>', { desc = 'Search with ripgrep' })
end
map('n', '<leader>*', '<Cmd>Grepper -tool rg -cword<CR>', { desc = 'Grep word under cursor' })
map({ 'n', 'x' }, 'gs', '<Plug>(GrepperOperator)', { desc = 'Grep motion or selection' })
map('n', '<leader>l', function()
    if vim.fn.getloclist(0, { winid = 0 }).winid ~= 0 then
        vim.cmd.lclose()
    else
        vim.diagnostic.setloclist()
    end
end, { desc = 'Toggle buffer diagnostics' })
