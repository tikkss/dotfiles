vim.pack.add({
  'https://github.com/ibhagwan/fzf-lua',
  'https://github.com/nvim-tree/nvim-web-devicons',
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

-- Go to file like RubyMine
local function select_query(window)
  local highlight = vim.fn.matchadd('Visual', [[\%1l^> \zs.\{-}\ze\s\{2,}]])
  local id = vim.api.nvim_create_namespace('select_query')
  vim.on_key(function(_, typed)
    if typed == '' then
      return
    end
    vim.on_key(nil, id)
    vim.fn.matchdelete(highlight, window.winid)
    if typed:find('^[^%c\128]') or typed == vim.keycode('<BS>') then
      vim.api.nvim_chan_send(vim.bo[window.bufnr].channel, vim.keycode('<C-u>'))
    end
  end, id)
end
local function go_to_file()
  require('fzf-lua').git_files({
    -- List tracked files first, because finding untracked files is slow on a Windows drive
    cmd = 'git -c core.quotepath=off ls-files -c; git -c core.quotepath=off ls-files -o --exclude-standard',
    file_icon_padding = ' ', -- Rex draws an icon larger before a normal space
    formatter = 'path.filename_first',
    fzf_opts = { ['--ignore-case'] = true, ['--tiebreak'] = 'begin,length' },
    git_icons = false, -- "git status" is slow on a Windows drive
    line_query = function(query) -- Open "name:line" at the line
      if query == '' then
        return nil, "'//" -- Show no files, because no path has "//"
      end
      local name, line = query:match('^(.*):(%d*)$')
      return line, name
    end,
    resume = true, -- Start with the last query
    winopts = { on_create = select_query, preview = { hidden = true } },
  })
end
vim.keymap.set('n', '<M-S-o>', go_to_file)
vim.keymap.set('n', '<D-S-o>', go_to_file) -- Command+Shift+O on Mac
