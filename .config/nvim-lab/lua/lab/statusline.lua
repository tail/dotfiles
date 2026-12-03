local theme = vim.deepcopy(require('lualine.themes.tokyonight-night'))
-- Keep the mode and clock filled while the rest of the bar blends into the editor.
for _, mode in pairs(theme) do
    if mode.b then mode.b.bg = 'None' end
    if mode.c then mode.c.bg = 'None' end
end

local function project_name()
    local root
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
        if client.root_dir and client.root_dir ~= '' then
            root = client.root_dir
            break
        end
    end
    if not root and vim.fn.exists('*FugitiveWorkTree') == 1 then
        root = vim.fn.FugitiveWorkTree()
    end
    if root and root ~= '' and vim.fn.resolve(root) ~= vim.fn.resolve(vim.fn.getcwd()) then
        return (vim.fs.basename(root):gsub('%%', '%%%%'))
    end
    return ''
end

local function highlight_filename(path)
    local directory, name = path:match('^(.*[/])([^/]+)$')
    local highlight = vim.bo.modified and 'MatchParen' or 'Bold'
    return (directory or '') .. '%#' .. highlight .. '#' .. (name or path)
end

vim.opt.showmode = false
require('lualine').setup({
    options = {
        theme = theme,
        globalstatus = true,
        always_show_tabline = false,
    },
    sections = {
        lualine_a = { 'mode' },
        lualine_b = { 'branch' },
        lualine_c = {
            { project_name, icon = '󱉭', color = 'Special' },
            { 'diagnostics', symbols = { error = ' ', warn = ' ', info = ' ', hint = ' ' } },
            { 'filetype', icon_only = true, separator = '', padding = { left = 1, right = 0 } },
            { 'filename', path = 1, fmt = highlight_filename, symbols = { readonly = '󰌾' } },
        },
        lualine_x = { { 'diff', symbols = { added = ' ', modified = ' ', removed = ' ' } } },
        lualine_y = {
            { 'progress', separator = ' ', padding = { left = 1, right = 0 } },
            { 'location', padding = { left = 0, right = 1 } },
        },
        lualine_z = { { 'datetime', style = '%H:%M', icon = '' } },
    },
    tabline = {
        lualine_a = { { 'tabs', mode = 1, max_length = function() return vim.o.columns end } },
    },
    extensions = { 'neo-tree' },
})
