-- Ask Claude to proofread the commit message, when it is written. Each correction shows below its mistake.
local mistakes = vim.api.nvim_create_namespace('proofread')
vim.diagnostic.config({ virtual_lines = true }, mistakes)
local prompt = 'You proofread the English of a git commit message. Every line of the message starts with its'
  .. ' number. The lines without a number are what git shows about the commit, such as the changed files and'
  .. ' the diff. Use them to understand the message, and do not proofread them.'
  .. ' Report misspelled words and clear grammar mistakes only, not style. Take names of tools, commands,'
  .. ' files and code as correct. Print one line for each mistake: the number of its line, ": ", the mistake'
  .. ' as it is written in that line, " => ", and the correction. Print nothing else.'
  .. ' Print nothing when there is no mistake.'
local function proofread()
  local buffer = vim.api.nvim_get_current_buf()
  local comment = vim.trim(vim.fn.system({ 'git', 'config', 'core.commentChar' }))
  comment = comment ~= '' and comment or '#'
  local message, context = {}, {} -- The context is the comments of git and the diff of "git commit -v"
  local in_diff = false
  for row, text in ipairs(vim.api.nvim_buf_get_lines(buffer, 0, 1000, false)) do -- Not all of a huge diff
    in_diff = in_diff or text:find('^. %-+ >8 %-+$') ~= nil
    if in_diff or vim.startswith(text, comment) then
      context[#context + 1] = text
    else
      message[#message + 1] = row .. ': ' .. text
    end
  end
  local command = { 'claude', '-p', '--model', 'sonnet', '--system-prompt', prompt,
    '--tools', '', '--strict-mcp-config', '--disable-slash-commands', '--no-session-persistence' } -- Start faster
  local stdin = table.concat(message, '\n') .. '\n\n' .. table.concat(context, '\n')
  vim.notify('Proofreading...')
  vim.system(command, { stdin = stdin }, vim.schedule_wrap(function(result)
    if not vim.api.nvim_buf_is_valid(buffer) then
      return
    end
    if result.code ~= 0 then
      return vim.notify(vim.trim(result.stderr .. result.stdout), vim.log.levels.ERROR)
    end
    local found = {}
    for row, wrong, right in result.stdout:gmatch('(%d+): ([^\n]+) => ([^\n]+)') do
      row = tonumber(row)
      local text = vim.api.nvim_buf_get_lines(buffer, row - 1, row, false)[1] or ''
      local first, last = text:find(wrong, 1, true)
      if first then
        local fix = { wrong = wrong, right = right }
        found[#found + 1] = { lnum = row - 1, col = first - 1, end_col = last, message = right, user_data = fix }
      else -- The line has changed since, or the mistake goes on to the next line
        found[#found + 1] = { lnum = row - 1, col = 0, message = wrong .. ' => ' .. right }
      end
    end
    vim.diagnostic.set(mistakes, buffer, found)
    vim.notify(#found == 0 and 'No mistakes' or 'Proofread')
  end))
end
vim.keymap.set('n', 'sc', proofread, { buffer = true })

-- Write all the corrections into the message. "u" takes them back.
local function fix_mistakes()
  local found = vim.diagnostic.get(0, { namespace = mistakes })
  table.sort(found, function(a, b) -- From the end, so that a correction does not move the ones before it
    return a.lnum > b.lnum or a.lnum == b.lnum and a.col > b.col
  end)
  local left = {} -- Those without a place, and those whose text has changed since
  for _, mistake in ipairs(found) do
    local fix = mistake.user_data
    local text = vim.api.nvim_buf_get_lines(0, mistake.lnum, mistake.lnum + 1, false)[1] or ''
    if fix and text:sub(mistake.col + 1, mistake.end_col) == fix.wrong then
      vim.api.nvim_buf_set_text(0, mistake.lnum, mistake.col, mistake.lnum, mistake.end_col, { fix.right })
    else
      left[#left + 1] = mistake
    end
  end
  vim.diagnostic.set(mistakes, 0, left)
  vim.notify('Fixed ' .. #found - #left .. ' of ' .. #found)
end
vim.keymap.set('n', 'sx', fix_mistakes, { buffer = true })
