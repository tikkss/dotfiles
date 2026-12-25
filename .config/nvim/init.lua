vim.pack.add({
  'https://github.com/ibhagwan/fzf-lua',
  'https://github.com/nvim-tree/nvim-web-devicons',
  'https://github.com/vim-test/vim-test',
})

vim.cmd.colorscheme('railscasts')

vim.o.colorcolumn = '+1' -- Only shown when 'textwidth' is set (e.g. gitcommit)
vim.o.cursorline = true
vim.o.expandtab = true
vim.o.number = true
vim.o.shiftwidth = 2
vim.o.signcolumn = 'yes' -- Keep room for the signs of changed lines, so that the text does not move
vim.o.tabstop = 2
vim.o.title = true -- Ends with "- Nvim", which tells Rex where to send the keys of zen
vim.o.wrap = false

-- Keep the history of each project apart: jumps, marks, commands, searches and registers.
-- A project is the checkout where nvim starts. "nvim -i" still chooses the file.
local project = vim.fs.root(vim.fn.getcwd(), '.git')
if project and vim.o.shadafile == '' then
  vim.o.shadafile = vim.fn.stdpath('state') .. '/shada/' .. project:gsub('/', '%%') .. '.shada'
end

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
vim.keymap.set('n', '<C-i>', '<C-i>') -- Without this, nvim takes Ctrl+I as Tab

-- Show only the code, in the middle of each window, like the Distraction Free Mode of RubyMine.
-- Blanks on the left of the signs put it there. The lines are not wrapped, so the right needs nothing.
local zen_width = 100 -- Most lines are shorter than 120, the right margin of RubyMine, so with that the code looks left of the middle
local zen -- The options to put back, while it is on
-- nvim draws no more than 47 columns on the left of the text. Where the windows are wider than the code and
-- 47 columns on both sides, a blank window on each side of the tab takes the rest.
local function pads_and_others(tab)
  local pads, others = {}, {}
  for _, window in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    if vim.w[window].zen_pad then
      pads[#pads + 1] = window
    elseif vim.api.nvim_win_get_config(window).relative == '' then
      others[#others + 1] = window
    end
  end
  return pads, others
end
local function side_by_side(layout) -- Are two windows beside each other? Each is narrow enough then
  if layout[1] == 'leaf' then
    return false, not vim.w[layout[2]].zen_pad
  end
  local found, parts = false, 0
  for _, part in ipairs(layout[2]) do
    local inside, has_window = side_by_side(part)
    found = found or inside
    parts = parts + (has_window and 1 or 0)
  end
  return found or layout[1] == 'row' and parts > 1, parts > 0
end
local function close_pads(tab)
  for _, pad in ipairs((pads_and_others(tab))) do
    pcall(vim.api.nvim_win_close, pad, true)
  end
end
local function pad_windows()
  local width = math.floor((vim.o.columns - zen_width - 2 * 47) / 2)
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local here = tab == vim.api.nvim_get_current_tabpage()
    local pads, others = pads_and_others(tab)
    if not zen or here and (width < 1 or side_by_side(vim.fn.winlayout())) then
      close_pads(tab)
      pads = {}
    elseif here and #pads == 0 and #others > 0 then
      local blank = vim.api.nvim_create_buf(false, true)
      vim.bo[blank].bufhidden = 'wipe'
      for _, side in ipairs({ 'left', 'right' }) do
        local pad = vim.api.nvim_open_win(blank, false, { split = side, win = -1, style = 'minimal' })
        vim.w[pad].zen_pad = true
        vim.wo[pad].fillchars = 'eob: ,vert: '
        vim.wo[pad].statusline = ' '
        vim.wo[pad].winfixbuf = true
        vim.wo[pad].winfixwidth = true
        pads[#pads + 1] = pad
      end
    end
    for _, pad in ipairs(pads) do
      if here and vim.api.nvim_win_get_width(pad) ~= width then
        vim.api.nvim_win_set_width(pad, width)
      end
    end
    for _, window in ipairs(others) do
      local options = { fillchars = #pads > 0 and 'vert: ' or '', statuscolumn = '' } -- No line beside a pad
      if zen and vim.bo[vim.api.nvim_win_get_buf(window)].buftype == '' then
        local blanks = math.floor((vim.api.nvim_win_get_width(window) - zen_width) / 2) - 2 -- The signs take 2
        -- No line numbers. The color of the cursor line starts at the left edge.
        options.statuscolumn = "%{%v:relnum == 0 ? '%#CursorLine#' : ''%}" .. (' '):rep(math.min(math.max(blanks, 0), 45)) .. '%=%s'
      end
      for name, value in pairs(options) do
        if vim.wo[window][name] ~= value then
          vim.wo[window][name] = value
        end
      end
    end
  end
end
-- Also when zen is off, because nvim keeps the options that a buffer had in a window, and brings them back with it
vim.api.nvim_create_autocmd({ 'BufWinEnter', 'TabEnter', 'VimResized', 'WinClosed', 'WinNew', 'WinResized' }, {
  callback = vim.schedule_wrap(pad_windows),
})
vim.api.nvim_create_autocmd('WinEnter', { -- Pass over a pad, on to the first window
  callback = function()
    if vim.w.zen_pad and #select(2, pads_and_others(0)) > 0 then
      vim.cmd.wincmd('w')
    end
  end,
  nested = true,
})
vim.api.nvim_create_autocmd({ 'QuitPre', 'WinClosed' }, { -- Do not leave the pads alone in a tab
  callback = function(args)
    local closing = args.event == 'QuitPre' and vim.api.nvim_get_current_win() or tonumber(args.match)
    local _, others = pads_and_others(0)
    if #others == 1 and others[1] == closing then
      close_pads(0)
    end
  end,
})
local function set_zen(on)
  if on == (zen ~= nil) then
    return
  elseif zen then
    for name, value in pairs(zen) do
      vim.o[name] = value
    end
    zen = nil
  else
    zen = {}
    -- A window above another one keeps its status line, so draw it as the line between them
    local hidden = { laststatus = 0, ruler = false, showtabline = 0, statusline = "%#WinSeparator#%{repeat('─', winwidth(0))}" }
    for name, value in pairs(hidden) do
      zen[name] = vim.o[name]
      vim.o[name] = value
    end
  end
  pad_windows()
  if vim.env.REX_BLOCK and vim.fn.executable('rex') == 1 then -- In Rex, hide the other panes too
    vim.system({ 'rex', 'zoom', vim.env.REX_BLOCK, on and '--on' or '--off' })
  end
end
vim.keymap.set('n', 'sz', function() set_zen(zen == nil) end)
-- The zen of Rex sends these keys, which no keyboard has, so that its key does both
vim.keymap.set({ 'n', 'i', 'x', 't' }, '<F13>', function() set_zen(true) end)
vim.keymap.set({ 'n', 'i', 'x', 't' }, '<F14>', function() set_zen(false) end)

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
    -- Part of Ruby. Sorbet tells which one, like "# File.open:" or "# class File"
    local hover = client:request_sync('textDocument/hover', params, 5000)
    return {}, hover and hover.result and hover.result.contents.value:match('\n# ([^\n]+)') or ''
  end
  return vim.lsp.util.locations_to_items(locations, client.offset_encoding)
end
local function grep(root, pattern, ...)
  local command = { 'git', 'grep', '--untracked', '-n', '-P', pattern, '--', ... }
  local lines = vim.system(command, { cwd = root }):wait().stdout:gsub('[^\n]+', root .. '/%0')
  return vim.split(lines, '\n', { trimempty = true })
end
local function grep_declarations(name)
  local root = vim.fs.root(0, '.git') -- Search the checkout of this file, which may be a worktree
  if not root then
    return {}
  end
  local pattern = ([=[^\s*((\w+ )?def (self\.)?NAME\b|(class|module) (\w+::)*NAME\b|(?=[A-Z])NAME\s*=[^=~>]|]=]
    .. [=[(scope|delegate|define_method|alias_method|attr_\w+|belongs_to|has_\w+)[ (]+(:\w+, *)*:NAME\b)]=]):gsub('NAME', name)
  return vim.fn.getqflist({ lines = grep(root, pattern, '*.rb'), efm = '%f:%l:%m' }).items
end
-- Find a part of Ruby, like "File.open" or "class File", in ruby/ruby cloned with ghq
local ruby_root
local grep_ruby
function grep_ruby(part)
  ruby_root = ruby_root or vim.fn.executable('ghq') == 1 and vim.fn.systemlist({ 'ghq', 'list', '-p', '-e', 'ruby/ruby' })[1]
  local owner, name = part:match('^([%w_:]+)[.#]([^ :(]+)')
  owner = owner or part:match('^%l+ ([%w_:]+)')
  if not ruby_root or not owner then
    return {}
  end
  local class = owner:match('[%w_]+$') -- "HTTP" for "Net::HTTP"
  -- C registers a method of File with "rb_cFile", and one of OpenSSL::X509::Store with "cX509Store"
  local pattern = name and [[rb_define_\w+\([a-z_]*VARIABLE, *"\QNAME\E"|^\s*def (\w+\.)?\QNAME\E(?![\w?!=.])]]
    or [[rb_define_(class|module)\w*\(.*"CLASS"|^\s*(class|module) (\w+::)*CLASS(?![\w:])]]
  if class == 'Kernel' then
    pattern = pattern .. [[|rb_define_global_function\("\QNAME\E"]]
  end
  pattern = pattern:gsub('VARIABLE', (owner:gsub('([%w_]+)::', '(%1)?'))):gsub('CLASS', class):gsub('NAME', function() return name end)
  local lines = grep(ruby_root, pattern, '*.c', '*.rb', ':!*test*', ':!*spec*', ':!*vendor*', ':!benchmark', ':!sample', ':!tool')
  -- Ruby code defines Net::HTTP in "net/http.rb", but a method of Kernel anywhere
  local file = '/' .. owner:gsub('::', '/'):lower() .. '.rb'
  local of_owner = vim.tbl_filter(function(line)
    local path = line:match('^[^:]+'):lower():gsub('[_-]', ''):gsub('builtin', '')
    return path:find('%.c$') or vim.endswith(path, file) or class == 'Kernel'
  end, lines)
  if name and #of_owner == 0 then -- Show the class, because the method name alone finds too much
    return grep_ruby('class ' .. owner)
  end
  lines = #of_owner > 0 and of_owner or lines
  for index, line in ipairs(lines) do -- Go on from where C registers the method to the C function
    local c_function = line:match('rb_define.-",%s*([%w_]+)')
    lines[index] = c_function and grep(ruby_root, '^' .. c_function .. [[\(]], '*.c')[1] or line
  end
  return vim.fn.getqflist({ lines = lines, efm = '%f:%l:%m' }).items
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
  local items, part_of_ruby = ask_sorbet('definition')
  -- For "new", only when the class itself is a part of Ruby, not when a class here inherits "initialize"
  local class = vim.fn.getline('.'):sub(1, vim.fn.col('.')):match('([%w_]+)%.n?e?w?$') or ' '
  if part_of_ruby and (name ~= 'new' or part_of_ruby:find(class .. '[.#]')) then
    items = grep_ruby(part_of_ruby)
    if #items == 0 then
      return vim.notify('Part of Ruby: ' .. name)
    end
  elseif name == 'new' and #items == 0 then -- Sorbet does not know "new(...)" and a class without "initialize"
    return go_to_initialize()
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

-- Show changed files with their diff, to read what an agent wrote
local go_to_first_or_last_change
local function show_changes()
  vim.api.nvim_exec_autocmds('FocusLost', {}) -- Save as when leaving nvim, so that the list has what is on the screen
  require('fzf-lua').git_status({
    actions = {
      ['ctrl-x'] = false, -- The default throws the changes of the file away
      ['enter'] = function(selected, opts) -- Open the file at its first change
        require('fzf-lua').actions.file_edit(selected, opts)
        go_to_first_or_last_change(true)
      end,
    },
    cwd = vim.fs.root(0, '.git'), -- The checkout of this file, which may be a worktree
    file_icon_padding = ' ',
  })
end
vim.keymap.set('n', 'sg', show_changes)

-- Mark the lines changed since the last commit, on the left
local committed = {} -- The text of each buffer at the last commit
local staged = {} -- The text of each buffer that "git add" has taken, to show its changes dim
local changes = vim.api.nvim_create_namespace('changes')
local overlay = false -- Show the lines of the last commit too, like a diff
local timer = assert(vim.uv.new_timer())
vim.api.nvim_set_hl(0, 'Added', { fg = '#A5C160' }) -- The green, blue and red of railscasts
vim.api.nvim_set_hl(0, 'Changed', { fg = '#6D9CBD' })
vim.api.nvim_set_hl(0, 'Removed', { fg = '#DA4938' })
vim.api.nvim_set_hl(0, 'AddedStaged', { fg = '#5E6A3E' }) -- The same colors, half way to the background
vim.api.nvim_set_hl(0, 'ChangedStaged', { fg = '#445968' })
vim.api.nvim_set_hl(0, 'RemovedStaged', { fg = '#75342C' })
-- The backgrounds of DiffAdd and DiffDelete, two fifths of the way to the green and red above
vim.api.nvim_set_hl(0, 'AddedText', { fg = '#E6E1DC', bg = '#4E7531' })
vim.api.nvim_set_hl(0, 'RemovedText', { fg = '#E6E1DC', bg = '#941D16', bold = true })
-- Compare without the line ends of Windows, which say nothing about what was changed. git has them in
-- a file that was committed with them, and nvim leaves them in the lines of a file that has both kinds.
local function lines_of(buffer)
  return vim.tbl_map(function(line)
    return (line:gsub('\r$', ''))
  end, vim.api.nvim_buf_get_lines(buffer, 0, -1, false))
end
local function changed_hunks(old, lines, cursor)
  local now = table.concat(lines, '\n') .. '\n'
  -- "linematch" tells changed lines from new lines that are next to them
  local hunks = vim.text.diff(old or now, now, { linematch = 40, result_type = 'indices' })
  for _, hunk in ipairs(hunks) do
    local _, removed, start, added = unpack(hunk)
    -- A new line next to the same line, like a blank one, can be either of them. Take the one at the cursor
    while removed == 0 and cursor < start and lines[start - 1] == lines[start + added - 1] do
      start = start - 1
    end
    hunk[3] = start
    hunk.first = math.max(start, 1) -- The lines to mark
    hunk.last = hunk.first + math.max(added, 1) - 1
  end
  return hunks
end
-- The parts that differ between a line of the last commit and the line that it became, as byte columns
local function changed_parts(old_line, new_line)
  local function ink(text) -- Blanks do not count, because lines with nothing else in common share them too
    return #text:gsub('%s+', '')
  end
  local sides, changed, total = {}, 0, 0
  for side, line in ipairs({ old_line, new_line }) do
    -- Compare by words, one on each line: a name, a word of Japanese as "w" moves over it, or any other character
    local words = line:gsub('[%w_]+', '%0\n'):gsub('[^%w_\n\128-\255]', '%0\n'):gsub('[\128-\255]+', function(text)
      return table.concat(vim.fn.split(text, [[\<\|\>]]), '\n') .. '\n'
    end)
    local ends = { [0] = 0 } -- The column where each word ends
    for word in words:gmatch('[^\n]*\n') do
      ends[#ends + 1] = ends[#ends] + #word - 1
    end
    sides[side] = { line = line, words = words, ends = ends, parts = {} }
    total = total + ink(line)
  end
  for _, hunk in ipairs(vim.text.diff(sides[1].words, sides[2].words, { result_type = 'indices' })) do
    for side, of in ipairs(sides) do
      local start, count = hunk[side * 2 - 1], hunk[side * 2]
      if count > 0 then
        local part = { of.ends[start - 1], of.ends[start + count - 1] }
        of.parts[#of.parts + 1] = part
        changed = changed + ink(of.line:sub(part[1] + 1, part[2]))
      end
    end
  end
  if changed * 2 > total then -- Mostly another line, where the few words that are the same mean nothing
    return {}, {}
  end
  return sides[1].parts, sides[2].parts
end
local function mark_changes(buffer)
  if not vim.api.nvim_buf_is_valid(buffer) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buffer, changes, 0, -1)
  local lines = lines_of(buffer)
  local old = vim.split(committed[buffer] or '', '\n')
  local cursor = buffer == vim.api.nvim_get_current_buf() and vim.fn.line('.') or #lines
  local unstaged = {} -- The lines with a change that "git add" has not taken
  for _, hunk in ipairs(changed_hunks(staged[buffer] or committed[buffer], lines, cursor)) do
    for line = hunk.first, hunk.last do
      unstaged[line] = true
    end
  end
  for _, hunk in ipairs(changed_hunks(committed[buffer], lines, cursor)) do
    local from, removed, start, added = unpack(hunk)
    local sign = added == 0 and { '▁', 'Removed' } or removed == 0 and { '█', 'Added' } or { '█', 'Changed' }
    for line = hunk.first, hunk.last do
      local sign_hl = sign[2] .. (unstaged[line] and '' or 'Staged')
      local mark = { sign_hl_group = sign_hl, sign_text = sign[1] }
      vim.api.nvim_buf_set_extmark(buffer, changes, line - 1, 0, mark)
    end
    if overlay and added > 0 then
      -- Not "line_hl_group", which would hide the color of the changed parts
      local mark = { end_row = hunk.last, hl_eol = true, hl_group = 'DiffAdd', priority = vim.hl.priorities.user }
      vim.api.nvim_buf_set_extmark(buffer, changes, hunk.first - 1, 0, mark)
    end
    if overlay and removed > 0 then
      local gone = {}
      for index = 0, removed - 1 do
        local old_line, row = old[from + index], start + index - 1
        local old_parts, new_parts = {}, {}
        if index < added then -- "linematch" has put a changed line beside the line that it was
          old_parts, new_parts = changed_parts(old_line, lines[row + 1])
        end
        for _, part in ipairs(new_parts) do
          local mark = { end_col = part[2], hl_group = 'AddedText' }
          vim.api.nvim_buf_set_extmark(buffer, changes, row, part[1], mark)
        end
        local texts, column = {}, 0
        for _, part in ipairs(old_parts) do
          texts[#texts + 1] = { old_line:sub(column + 1, part[1]), 'DiffDelete' }
          texts[#texts + 1] = { old_line:sub(part[1] + 1, part[2]), 'RemovedText' }
          column = part[2]
        end
        texts[#texts + 1] = { old_line:sub(column + 1), 'DiffDelete' }
        gone[#gone + 1] = texts
      end
      local above = added > 0 or start == 0 -- Lines that are only removed were below this line
      local mark = { virt_lines = gone, virt_lines_above = above }
      vim.api.nvim_buf_set_extmark(buffer, changes, hunk.first - 1, 0, mark)
    end
  end
end
vim.keymap.set('n', 'sd', function()
  overlay = not overlay
  mark_changes(vim.api.nvim_get_current_buf())
end)
-- Read the texts at the last commit and in the index again, because a commit or "git add" may have been made
local function read_from_git(buffer, wait)
  local file = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(buffer))
  if not file or vim.bo[buffer].buftype ~= '' then
    return
  end
  -- One git prints both texts, because every start of git takes time on a Windows drive
  local cat = { 'git', '-C', vim.fs.dirname(file), 'cat-file', '--batch' }
  local name = './' .. vim.fs.basename(file) .. '\n'
  local function mark(result)
    if not vim.api.nvim_buf_is_valid(buffer) then
      return
    end
    local output, position = result.stdout, 1
    local function next_text() -- "ID blob SIZE", the text and a line end. Without the text, "NAME missing"
      local header_end = output:find('\n', position, true) or #output
      local size = tonumber(output:sub(position, header_end):match(' blob (%d+)\n$'))
      position = header_end + 1 + (size and size + 1 or 0)
      local text = size and output:sub(header_end + 1, header_end + size):gsub('\r\n', '\n') -- As lines_of
      if text and vim.bo[buffer].bomb then -- nvim has taken the byte order mark off the first line
        text = text:gsub('^\239\187\191', '')
      end
      return text
    end
    committed[buffer] = next_text()
    staged[buffer] = next_text()
    mark_changes(buffer)
  end
  if wait then
    mark(vim.system(cat, { stdin = 'HEAD:' .. name .. ':' .. name }):wait())
  else
    vim.system(cat, { stdin = 'HEAD:' .. name .. ':' .. name }, vim.schedule_wrap(mark))
  end
end
vim.api.nvim_create_autocmd({ 'BufEnter', 'BufWritePost', 'FileChangedShellPost', 'FocusGained' }, {
  callback = function(args)
    read_from_git(args.buf)
  end,
})
vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI' }, {
  callback = function(args) -- Wait until typing stops for a moment
    timer:start(100, 0, vim.schedule_wrap(function()
      mark_changes(args.buf)
    end))
  end,
})

-- Go to the next or previous change, through the changed files in the order of "sg"
local function changed_runs(buffer) -- The first and the last line of each run of marked lines
  local runs = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buffer, changes, 0, -1, {})) do
    local line = mark[2] + 1
    local run = runs[#runs]
    if run and line <= run[2] + 1 then
      run[2] = line
    else
      runs[#runs + 1] = { line, line }
    end
  end
  return runs
end
function go_to_first_or_last_change(first) -- Of a file just opened. A new file has no marks, so its top
  read_from_git(vim.api.nvim_get_current_buf(), true) -- The marks are needed now
  local runs = changed_runs(0)
  local run = runs[first and 1 or #runs] or { 1 }
  vim.fn.cursor(run[1], 1)
  vim.cmd('normal! zz')
end
local function changed_files(root) -- Only those to read here, so not a deleted file or a binary one
  -- Without renames, every entry is "XY path". A renamed file is new, as it is for the marks.
  local status = { 'git', '--no-optional-locks', 'status', '--porcelain', '-z', '-u', '--no-renames' }
  local entries = vim.split(vim.system(status, { cwd = root }):wait().stdout, '\0', { trimempty = true })
  local files = vim.tbl_map(function(entry)
    return root .. '/' .. entry:sub(4)
  end, entries)
  return vim.tbl_filter(function(file)
    if vim.fn.filereadable(file) == 0 then
      return false
    end
    local handle = assert(io.open(file, 'rb'))
    local start = handle:read(8000) or ''
    handle:close()
    return not start:find('\0', 1, true) -- As git does, take a file with a NUL byte near its start as binary
  end, files)
end
local function go_to_change(forward)
  local line = vim.fn.line('.')
  local runs = changed_runs(0)
  local run
  if forward then
    run = vim.iter(runs):find(function(later) return later[1] > line end)
  else
    run = vim.iter(runs):rfind(function(earlier) return earlier[1] < line end)
  end
  if run then
    vim.cmd("normal! m'") -- Come back with Ctrl+O
  else -- Go on to the next changed file
    vim.api.nvim_exec_autocmds('FocusLost', {}) -- Save, so that git knows the changes on the screen
    local root = vim.fs.root(0, '.git') -- The checkout of this file, which may be a worktree
    local files = root and changed_files(root) or {}
    local here = vim.iter(files):enumerate():find(function(_, file)
      return file == vim.api.nvim_buf_get_name(0)
    end) or forward and 0 or #files + 1 -- From a file without changes, start at either end
    local file = files[here + (forward and 1 or -1)]
    if not file then
      return vim.notify('No more changes')
    end
    vim.cmd.edit(vim.fn.fnameescape(file))
    return go_to_first_or_last_change(forward)
  end
  vim.fn.cursor(run[1], 1)
  vim.cmd('normal! zz')
end
vim.keymap.set('n', '<C-j>', function() go_to_change(true) end) -- One stroke, because it is pressed many times
vim.keymap.set('n', '<C-k>', function() go_to_change(false) end) -- J and K go down and up like j and k

-- Stage the change at the cursor, or unstage it when all of it is staged. The marks of a staged change are dim.
-- A new file has no marks, so all of it is staged or unstaged.
local function hunks_in_run(diff, run, lines, index_offset) -- As a patch that git can apply alone
  -- The diff is from the index to the file. With "index_offset", it is from the index to the last commit.
  local patch, found, skipped, above = {}, false, 0, 0
  local in_run = true -- The lines before the first hunk name the file
  for _, text in ipairs(vim.split(diff, '\n', { trimempty = true })) do
    local from, removed, start, added = text:match('^@@ %-(%d+),?(%d*) %+(%d+),?(%d*) @@')
    if from then
      removed, added = tonumber(removed) or 1, tonumber(added) or 1
      -- The lines that mark_changes marks for this hunk. The index is as many lines behind the file
      -- as the changes above that are not staged have added.
      local first, count, gone = tonumber(start), added, removed
      if index_offset then
        first, count, gone = from + index_offset, removed, added
      end
      first = math.max(first, 1)
      -- It may have marked new lines higher than git has them, like a blank line among blank lines
      while gone == 0 and run[2] < first and lines[first - 1] == lines[first + count - 1] do
        first = first - 1
      end
      in_run = first <= run[2] and run[1] <= first + math.max(count, 1) - 1
      if in_run then
        -- git puts the hunk where its new lines start, which is higher without the hunks left out
        text = text:gsub('%+%d+', '+' .. start - skipped, 1)
        found = true
      else
        skipped = skipped + added - removed
        above = above + (first < run[1] and added - removed or 0)
      end
    end
    if in_run then
      patch[#patch + 1] = text
    end
  end
  return found and table.concat(patch, '\n') .. '\n', above
end
local function stage_or_unstage_change()
  local buffer = vim.api.nvim_get_current_buf()
  vim.cmd('silent! update') -- git reads the file, not the buffer
  local file = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(buffer))
  if not file then
    return
  end
  if not committed[buffer] then
    read_from_git(buffer, true) -- Make sure that the file is new, and not only just opened
  end
  local function git(command, stdin)
    local words = { 'git', '-C', vim.fs.dirname(file), unpack(command) }
    return vim.system(words, { stdin = stdin }):wait()
  end
  local name = vim.fs.basename(file)
  local lines = lines_of(buffer)
  local result, unstaged
  if not committed[buffer] then
    unstaged = staged[buffer] == table.concat(lines, '\n') .. '\n'
    result = git(unstaged and { 'restore', '--staged', '--', name } or { 'add', '--', name })
  else
    local line = vim.fn.line('.')
    local run = vim.iter(changed_runs(buffer)):find(function(marked)
      return marked[1] <= line and line <= marked[2]
    end)
    if not run then
      return vim.notify('No change here')
    end
    local patch, above = hunks_in_run(git({ 'diff-files', '-p', '-U0', '--', name }).stdout, run, lines)
    if not patch then -- All of the run is staged, so take it out of the index
      local to_commit = git({ 'diff-index', '--cached', '-R', '-p', '-U0', 'HEAD', '--', name }).stdout
      patch = hunks_in_run(to_commit, run, lines, above)
      unstaged = true
    end
    if not patch then
      return vim.notify('No change here')
    end
    -- "nowarn", so that git never takes the line ends of Windows off as blanks at the end of a line
    result = git({ 'apply', '--cached', '--unidiff-zero', '--whitespace=nowarn', '-' }, patch)
  end
  if result.code == 0 then
    vim.notify(unstaged and 'Unstaged' or 'Staged')
    read_from_git(buffer, true)
  else
    vim.notify(vim.trim(result.stderr), vim.log.levels.ERROR)
  end
end
vim.keymap.set('n', 'sa', stage_or_unstage_change)

-- Save like RubyMine, when leaving nvim for another pane or application.
-- Only files that are in the last commit, so not a commit message or a file outside git.
vim.api.nvim_create_autocmd('FocusLost', {
  callback = function()
    for buffer in pairs(committed) do
      if vim.api.nvim_buf_is_valid(buffer) and vim.bo[buffer].modified then
        vim.api.nvim_buf_call(buffer, function()
          vim.cmd('silent! update')
        end)
      end
    end
  end,
  nested = true, -- Let the events of a save happen, as they do for ":w"
})
