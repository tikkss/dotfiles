vim.pack.add({
  'https://github.com/ibhagwan/fzf-lua',
  'https://github.com/nvim-tree/nvim-web-devicons',
})

vim.cmd.colorscheme('railscasts')

vim.o.colorcolumn = '+1' -- Only shown when 'textwidth' is set (e.g. gitcommit)
vim.o.expandtab = true
vim.o.number = true
vim.o.shiftwidth = 2
vim.o.tabstop = 2
vim.o.wrap = false

-- Copy yanked text to the clipboard through the terminal, which also works on a remote host
vim.api.nvim_create_autocmd('TextYankPost', {
  callback = function()
    require('vim.ui.clipboard.osc52').copy('+')({ vim.fn.getreg('"') })
  end,
})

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
  local git = 'git -c core.quotepath=off '
  require('fzf-lua').git_files({
    -- List tracked files first, because finding untracked files is slow on a Windows drive.
    -- The last command lists files ignored by name like config/database.yml, not by a wildcard like *.o.
    cmd = git .. 'ls-files -c; ' .. git .. 'ls-files -o --exclude-standard; '
      .. git .. 'ls-files -o -i --exclude-standard --directory | '
      .. git .. "check-ignore -v --stdin | grep -v -e '[*].*\t' -e '/$' | cut -f2",
    file_icon_padding = ' ', -- Rex draws an icon larger before a normal space
    formatter = 'path.filename_first',
    fzf_opts = {
      ['--ignore-case'] = true,
      ['--scheme'] = false, -- The default "path" sometimes overrides --tiebreak
      ['--tiebreak'] = 'begin,length',
    },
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

-- Find in files like RubyMine
local function find_in_files()
  require('fzf-lua').live_grep({
    cmd = 'git -c core.quotepath=off grep --untracked -I --line-number --column --color=always'
      .. ' --ignore-case --fixed-strings -e',
    file_icon_padding = ' ',
    fn_transform_cmd = function(query, cmd) -- "path:app/models" in the query limits where to search
      local before, path, after = (' ' .. query .. ' '):match('^(.-) path:(%S+) (.*)$')
      local text = path and vim.trim(before .. ' ' .. after) or ''
      if text ~= '' then
        return cmd .. vim.fn.shellescape(text) .. ' -- ' .. vim.fn.shellescape(path .. '*'), text
      end
    end,
    resume = true,
    winopts = { on_create = select_query, preview = { layout = 'vertical' } },
  })
end
vim.keymap.set('n', '<M-S-f>', find_in_files)
vim.keymap.set('n', '<D-S-f>', find_in_files) -- Command+Shift+F on Mac

-- Go to declaration or usages like RubyMine.
-- Sorbet finds them. It needs no Ruby and no gems, and starts when it is first asked.
local fresh_clients = {} -- Sorbet clients that know the files as they are now
vim.api.nvim_create_autocmd({ 'FocusGained', 'VimResume' }, {
  callback = function() -- Something else may have changed files, like "git switch"
    fresh_clients = {}
  end,
})
vim.lsp.config('sorbet', {
  cmd = function(dispatchers, config)
    local root = vim.uv.fs_realpath(config.root_dir)
    local ignore = '--ignore=/node_modules,/vendor'
    -- Do not read other worktrees inside this checkout, like .claude/worktrees/NAME
    local worktrees = vim.system({ 'git', 'worktree', 'list', '--porcelain' }, { cwd = root }):wait().stdout
    for path in ('\n' .. worktrees):gmatch('\nworktree ([^\n]+)') do
      if vim.startswith(path, root .. '/') then
        ignore = ignore .. ',' .. path:sub(#root + 1)
      end
    end
    local command = { 'sorbet', '--lsp', '--disable-watchman', '--typed=true', ignore, '.' }
    return vim.lsp.rpc.start(command, dispatchers, { cwd = root })
  end,
  filetypes = { 'ruby' },
  handlers = { ['textDocument/publishDiagnostics'] = function() end }, -- Too many in code without types
  root_markers = { '.git' },
  workspace_required = true,
})
local files = {} -- Keep old names, so that Sorbet also learns about deleted files
local function start_sorbet()
  if vim.bo.filetype ~= 'ruby' or not vim.fs.root(0, '.git') or vim.fn.executable('sorbet') == 0 then
    return
  end
  vim.lsp.enable('sorbet') -- From now on, Sorbet also learns what is typed in every Ruby buffer
  local client
  vim.wait(5000, function()
    client = vim.lsp.get_clients({ bufnr = 0, name = 'sorbet' })[1]
    return client ~= nil
  end, 10)
  if not client then
    return
  end
  if not fresh_clients[client.id] then
    -- Ask Sorbet to check the files again. It reads only the changed ones.
    -- Watchman would send this message, but that is one more tool.
    local result = vim.system({ 'git', '-c', 'core.quotepath=off', 'ls-files', '*.rb' }, { cwd = client.root_dir }):wait()
    for file in result.stdout:gmatch('[^\n]+') do
      files[file] = true
    end
    local params = { version = '', clock = '', is_fresh_instance = false, files = vim.tbl_keys(files) }
    client:notify('sorbet/watchmanFileChange', params)
    fresh_clients[client.id] = true
  end
  return client
end
local function ask_sorbet(method)
  local client = start_sorbet()
  if not client then
    return {}
  end
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  params.context = { includeDeclaration = false }
  local response = client:request_sync('textDocument/' .. method, params, 5000)
  local locations = response and response.result or {}
  if locations[1] and vim.startswith(locations[1].uri, 'https:') then
    return {}, true -- Part of Ruby
  end
  return vim.lsp.util.locations_to_items(locations, client.offset_encoding)
end
local function grep_declarations(name)
  local root = vim.fs.root(0, '.git') -- Search the checkout of this file, which may be a worktree
  if not root then
    return {}
  end
  local pattern = ([=[^\s*((\w+ )?def (self\.)?NAME\b|(class|module) (\w+::)*NAME\b|(?=[A-Z])NAME\s*=[^=~>]|]=]
    .. [=[(scope|delegate|define_method|alias_method|attr_\w+|belongs_to|has_\w+)[ (]+(:\w+, *)*:NAME\b)]=]):gsub('NAME', name)
  local command = { 'git', 'grep', '--untracked', '-n', '-P', pattern, '--', '*.rb' }
  local lines = vim.system(command, { cwd = root }):wait().stdout:gsub('[^\n]+', root .. '/%0')
  return vim.fn.getqflist({ lines = vim.split(lines, '\n', { trimempty = true }), efm = '%f:%l:%m' }).items
end
local function open(title, name, items)
  vim.fn.setqflist({}, ' ', { title = title .. ': ' .. name, items = items })
  if #items == 0 then
    vim.notify(title .. ' not found: ' .. name)
  elseif #items == 1 then
    vim.cmd.cfirst()
  else
    local winopts = { title = ' ' .. title .. ' ', preview = { layout = 'vertical' } }
    require('fzf-lua').quickfix({ file_icon_padding = ' ', winopts = winopts })
  end
end
local go_to_declaration_or_usages
local function go_to_initialize()
  if vim.fn.search([[\k\+\.new\>]], 'b', vim.fn.line('.')) > 0 then
    go_to_declaration_or_usages() -- Go to the class
  else
    vim.cmd("normal! m'") -- Come back with Ctrl+O
    vim.fn.search([[^\s*def ]], 'bc')
    vim.fn.search([[^ \{,]] .. vim.fn.indent('.') - 1 .. [[}class \zs\u]], 'b')
  end
  local indent = vim.fn.getline('.'):match('^( *)class ')
  if indent then
    local last_line = vim.fn.search('^' .. indent .. [[end\>]], 'nW')
    vim.fn.search('^' .. indent .. [[  def \zsinitialize\>]], '', last_line)
  end
end
function go_to_declaration_or_usages()
  local name = vim.fn.expand('<cword>')
  local items, is_ruby = ask_sorbet('definition')
  if #items == 0 and name == 'new' then -- Sorbet does not know "new(...)" and a class without "initialize"
    return go_to_initialize()
  elseif is_ruby then
    return vim.notify('Part of Ruby: ' .. name)
  elseif #items == 0 then
    items = grep_declarations(name)
  end
  local function is_here(item)
    return item.filename == vim.api.nvim_buf_get_name(0) and item.lnum == vim.fn.line('.')
  end
  if vim.iter(items):any(is_here) then
    return open('Usages', name, vim.iter(ask_sorbet('references')):filter(function(item) return not is_here(item) end):totable())
  end
  for _, item in ipairs(items) do -- Put the cursor on the name, not on "def"
    item.col = vim.fn.match(item.text, [[\<\(]] .. name .. [[\|initialize\)\>]]) + 1
  end
  open('Declarations', name, items)
end
vim.keymap.set('n', '<M-b>', go_to_declaration_or_usages)
vim.keymap.set('n', '<D-b>', go_to_declaration_or_usages) -- Command+B on Mac
