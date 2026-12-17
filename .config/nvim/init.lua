vim.pack.add({
  'https://github.com/ibhagwan/fzf-lua',
  'https://github.com/nvim-tree/nvim-web-devicons', -- Needs a Nerd Font
})

vim.o.colorcolumn = '+1' -- Only shown when 'textwidth' is set (e.g. gitcommit)
vim.o.expandtab = true
vim.o.number = true
vim.o.shiftwidth = 2
vim.o.tabstop = 2
vim.o.wrap = false

-- Copy yanked text to the system clipboard
if vim.fn.has('wsl') == 1 then
  -- The default tools may wait for the X server of WSLg
  vim.api.nvim_create_autocmd('TextYankPost', {
    callback = function()
      vim.fn.system('clip.exe', vim.fn.getreg('"'))
    end,
  })
else
  vim.o.clipboard = 'unnamed'
end

-- Go to file like RubyMine
vim.keymap.set('n', '<M-S-o>', function()
  require('fzf-lua').git_files({
    -- List tracked files first, because finding untracked files is slow on a Windows drive
    cmd = 'git -c core.quotepath=off ls-files -c; git -c core.quotepath=off ls-files -o --exclude-standard',
    file_icon_padding = ' ', -- Rex draws an icon larger before a normal space
    formatter = 'path.filename_first',
    fzf_opts = { ['--ignore-case'] = true, ['--tiebreak'] = 'begin,length' },
    git_icons = false, -- "git status" is slow on a Windows drive
    line_query = true,
    winopts = { preview = { hidden = true } },
  })
end)

-- Split window
vim.keymap.set('n', 'ss', '<Cmd>split<CR><C-w>w')
vim.keymap.set('n', 'sv', '<Cmd>vsplit<CR><C-w>w')
-- Move window
vim.keymap.set('n', '<Space>', '<C-w>w')
vim.keymap.set('n', 'sh', '<C-w>h')
vim.keymap.set('n', 'sj', '<C-w>j')
vim.keymap.set('n', 'sk', '<C-w>k')
vim.keymap.set('n', 'sl', '<C-w>l')
-- Resize window
vim.keymap.set('n', '<C-w><Left>', '<C-w><')
vim.keymap.set('n', '<C-w><Right>', '<C-w>>')
vim.keymap.set('n', '<C-w><Up>', '<C-w>+')
vim.keymap.set('n', '<C-w><Down>', '<C-w>-')

-- Edit tab
vim.keymap.set('n', 'te', ':tabedit ')
-- Move tab
vim.keymap.set('n', '<S-Tab>', '<Cmd>tabprevious<CR>')
vim.keymap.set('n', '<Tab>', '<Cmd>tabnext<CR>')
