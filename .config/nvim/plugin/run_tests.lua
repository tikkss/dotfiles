-- Run tests like RubyMine, with vim-test.
-- My clone has the runner of test-unit, until vim-test itself has it.
local vim_test = vim.fn.expand('~/src/github.com/vim-test/vim-test')
if vim.fn.isdirectory(vim_test) == 0 then
  return -- This machine has no clone
end
vim.opt.runtimepath:prepend(vim_test)
vim.cmd.source(vim_test .. '/plugin/test.vim')

vim.g['test#ruby#bundle_exec'] = 0 -- The tests find lib/ by themselves, and the gems may not be installed for Bundler

-- Show the output below, and keep it to find the failed tests
local last = {} -- The directory of the last run, and what it printed
local terminal
vim.g['test#project_root'] = function()
  if vim.api.nvim_get_current_buf() == terminal then
    return last.directory -- The output has no checkout, so run where it ran
  end
  return vim.fs.root(0, '.git') or vim.fn.getcwd() -- The checkout of this file, which may be a worktree
end
local function open(path, line) -- In the window of the code
  if not vim.startswith(path, '/') then
    path = last.directory .. '/' .. path
  end
  if vim.fn.filereadable(path) == 1 then
    if vim.api.nvim_win_get_config(0).relative ~= '' then
      vim.cmd.close() -- The large window of the output covers the code
    end
    if vim.api.nvim_get_current_buf() == terminal then
      vim.cmd.wincmd('p')
    end
    vim.cmd.edit(vim.fn.fnameescape(path))
    vim.fn.cursor(tonumber(line), 1)
  end
end
local function open_location() -- Like a link in RubyMine: open "path:line" of this line
  local path, line = vim.fn.getline('.'):match('([^%s:]+):(%d+)')
  if path then
    open(path, line)
  end
end
-- Ctrl+O must not bring the code to a window of the output: a new window has the jumps of the window it came from
local function show_only_output()
  vim.wo[0][0].winfixbuf = true
  vim.cmd.clearjumps()
end
local function run(command)
  local this = { directory = vim.fn.getcwd(), output = '' }
  last = this
  vim.cmd('silent! wall') -- Save like RubyMine, so that the tests see what is on the screen
  if vim.api.nvim_win_get_config(0).relative ~= '' then
    vim.cmd.close() -- The large window of the output shows the old run
  end
  local old = terminal
  local window = old and vim.fn.bufwinid(old) or -1
  if window == -1 then
    vim.cmd('botright 15new')
  else -- Keep the window, so that the code above does not move
    vim.api.nvim_set_current_win(window)
    vim.wo[0][0].winfixbuf = false
    vim.api.nvim_win_set_buf(window, vim.api.nvim_create_buf(true, false))
  end
  show_only_output()
  terminal = vim.api.nvim_get_current_buf()
  if old and vim.api.nvim_buf_is_valid(old) then
    vim.api.nvim_buf_delete(old, { force = true }) -- Also stops tests that are still running
  end
  vim.keymap.set('n', '<CR>', open_location, { buffer = terminal })
  vim.keymap.set('n', '<LeftRelease>', open_location, { buffer = terminal })
  vim.fn.jobstart(command, {
    on_stdout = function(_, data)
      this.output = this.output .. table.concat(data, '\n')
    end,
    term = true,
  })
  vim.cmd('normal! G') -- Follow the output
  vim.cmd.wincmd('p')
end
vim.g['test#custom_strategies'] = { below = run }
vim.g['test#strategy'] = 'below'
-- Quit nvim from the last window of the code, without closing the output first
vim.api.nvim_create_autocmd('QuitPre', {
  callback = function()
    local others = vim.tbl_filter(function(window)
      return window ~= vim.api.nvim_get_current_win() and vim.api.nvim_win_get_config(window).relative == ''
    end, vim.api.nvim_list_wins())
    if #others == 1 and vim.api.nvim_win_get_buf(others[1]) == terminal then
      vim.api.nvim_buf_delete(terminal, { force = true }) -- Also stops tests that are still running
    end
  end,
})

-- vim-test asks this file or the last test file which runner to use.
-- Without both, tell it a test file of this checkout as the last one.
local function run_all_tests()
  if vim.fn['test#exists']() == 0 and not vim.g['test#last_position'] then
    local root = vim.g['test#project_root']()
    local test = vim.fs.find(function(name)
      return name:match('^test[_-].*%.rb$') or (name:match('[_-]test%.rb$') and not name:match('^run'))
    end, { path = root .. '/test', type = 'file' })[1]
    if test then
      vim.g['test#last_position'] = { file = vim.fs.relpath(root, test), line = 1, col = 1 }
    end
  end
  vim.cmd.TestSuite()
end

-- Find the failed tests in the last output.
-- test-unit prints "Failure: test_name(TestCase)" or "Error: test_name(TestCase): message", in color,
-- and then the backtrace, which ends with the line of the test.
local function failed_tests()
  local failed = {}
  local in_backtrace = false
  local output = (last.output or ''):gsub('\27%[[%d;]*m', '')
  for _, text in ipairs(vim.split(output, '\r?\n')) do
    local label, name, test_case = text:match('^(%a+): (.-)%((%u[^()]*)%)%f[:%z]')
    local path, line = text:match('^(.-):(%d+):in ')
    if label == 'Failure' or label == 'Error' then
      table.insert(failed, { name = name, test_case = test_case, title = text })
      in_backtrace = true
    elseif in_backtrace and path then
      failed[#failed].path, failed[#failed].line = path, line
    else
      in_backtrace = false
    end
  end
  return failed
end

local function any_of(names) -- A Ruby regexp that matches one of the names, quoted for the shell
  local escaped = vim.tbl_map(function(name)
    return (name:gsub('%p', '\\%0'))
  end, vim.tbl_keys(names))
  return vim.fn.shellescape([[/\A(?:]] .. table.concat(escaped, '|') .. [[)\z/]])
end
local function run_failed_tests() -- test-unit has no option for this
  local names, test_cases = {}, {}
  for _, test in ipairs(failed_tests()) do
    names[test.name] = true
    test_cases[test.test_case] = true
  end
  if next(names) then
    -- Filters narrow each other, so this also runs a test of the same name in another failed test case
    local filters = '--name=' .. any_of(names) .. ' --testcase=' .. any_of(test_cases)
    if vim.g['test#last_command']:match('rake test') then -- Rake passes TESTOPTS to test-unit through one more shell
      filters = 'TESTOPTS=' .. vim.fn.shellescape(filters)
    end
    vim.g['test#last_command'] = vim.g['test#last_command'] .. ' ' .. filters -- It loaded the failed tests, so narrow it
    vim.cmd.TestLast()
  else
    vim.notify('No failed tests in the last run')
  end
end
vim.api.nvim_create_user_command('TestFailed', run_failed_tests, {})

-- Open the line of a failed test, and show its message at the top of the output
local function go_to_failed_test(step)
  local failed = vim.tbl_filter(function(test)
    return test.path
  end, failed_tests())
  if #failed == 0 then
    return vim.notify('No failed tests in the last run')
  end
  last.shown = math.min(math.max((last.shown or 0) + step, 1), #failed) -- Stay at the first and the last
  local test = failed[last.shown]
  open(test.path, test.line)
  local window = vim.fn.bufwinid(terminal)
  for row, text in ipairs(window ~= -1 and vim.api.nvim_buf_get_lines(terminal, 0, -1, false) or {}) do
    if text:match('^%a+: ') and vim.startswith(test.title, text) then -- The terminal may have wrapped the title
      vim.api.nvim_win_call(window, function()
        vim.fn.cursor(row, 1)
        vim.cmd('normal! zt')
      end)
      break
    end
  end
  vim.notify(('Failed test %d of %d'):format(last.shown, #failed))
end
-- Read a long message in a large window over the code, so that the code below it does not move
local function zoom_output()
  local window = terminal and vim.fn.bufwinid(terminal) or -1
  if vim.api.nvim_win_get_config(0).relative ~= '' then
    vim.cmd.close()
  elseif window ~= -1 then
    local top = vim.api.nvim_win_call(window, function()
      return vim.fn.line('w0')
    end)
    local size = { width = vim.o.columns - 2, height = vim.o.lines - vim.o.cmdheight - 3 }
    vim.api.nvim_open_win(terminal, true, vim.tbl_extend('error', size, { relative = 'editor', row = 0, col = 0, border = 'rounded' }))
    show_only_output()
    vim.fn.winrestview({ topline = top, lnum = top }) -- Go on reading from the same line
  end
end
local function go_to_next_failed_test()
  go_to_failed_test(1)
end
local function go_to_previous_failed_test()
  go_to_failed_test(-1)
end

vim.keymap.set('n', '<M-S-r>', '<Cmd>TestNearest<CR>')
vim.keymap.set('n', '<D-S-r>', '<Cmd>TestNearest<CR>') -- Command+Shift+R on Mac
vim.keymap.set('n', '<M-r>', '<Cmd>TestLast<CR>')
vim.keymap.set('n', '<D-r>', '<Cmd>TestLast<CR>') -- Command+R on Mac
-- RubyMine has no keys for the rest
vim.keymap.set('n', '<M-S-a>', run_all_tests)
vim.keymap.set('n', '<D-S-a>', run_all_tests) -- Command+Shift+A on Mac
vim.keymap.set('n', 'sta', run_all_tests)
vim.keymap.set('n', '<M-S-e>', run_failed_tests) -- E of errors, because find_in_files has F
vim.keymap.set('n', '<D-S-e>', run_failed_tests) -- Command+Shift+E on Mac
vim.keymap.set('n', 'stf', run_failed_tests)
vim.keymap.set('n', '<M-S-j>', go_to_next_failed_test) -- J and K go down and up like j and k
vim.keymap.set('n', '<D-S-j>', go_to_next_failed_test) -- Command+Shift+J on Mac
vim.keymap.set('n', '<M-S-k>', go_to_previous_failed_test)
vim.keymap.set('n', '<D-S-k>', go_to_previous_failed_test) -- Command+Shift+K on Mac
vim.keymap.set('n', '<M-S-m>', zoom_output) -- M of maximize
vim.keymap.set('n', '<D-S-m>', zoom_output) -- Command+Shift+M on Mac
