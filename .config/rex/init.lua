-- tmux-like keybindings (prefix: ctrl+s, same as ~/.tmux.conf)
local prefix = "ctrl+s"

local function bind(key, action, args)
  rex.bind(prefix .. ">" .. key, action, args)
end

-- Send the prefix itself to the terminal with prefix prefix
bind("ctrl+s", "pane.send_key", { key = prefix })

-- Window (tab)
bind("c", "client.tab.new")
bind("n", "client.tab.next")
bind("p", "client.tab.previous")
bind(",", "client.tab.rename")

-- Pane (vim-like, same as ~/.tmux.conf)
bind("s", "pane.split", { direction = "down" })
bind("v", "pane.split", { direction = "right" })
bind("h", "pane.focus", { direction = "left" })
bind("j", "pane.focus", { direction = "down" })
bind("k", "pane.focus", { direction = "up" })
bind("l", "pane.focus", { direction = "right" })
bind("z", "pane.zoom")
bind("x", "pane.close")
bind("shift+=", "pane.resize", { direction = "up", amount = 20 }) -- +
bind("-", "pane.resize", { direction = "down", amount = 20 })
bind("shift+,", "pane.resize", { direction = "left", amount = 20 }) -- <
bind("shift+.", "pane.resize", { direction = "right", amount = 20 }) -- >
bind("e", "pane.float") -- popup

-- Copy mode (built-in, vim keys): y or enter yanks and leaves, q or escape leaves
bind("[", "pane.copy_mode.enter")

-- Resize mode: prefix r, then h/j/k/l repeatedly, escape or q to leave
rex.mode("resize", { exclusive = true })
bind("r", "client.mode.enter", { name = "resize" })
rex.bind("resize/h", "pane.resize", { direction = "left" })
rex.bind("resize/j", "pane.resize", { direction = "down" })
rex.bind("resize/k", "pane.resize", { direction = "up" })
rex.bind("resize/l", "pane.resize", { direction = "right" })
rex.bind("resize/=", "pane.balance")
rex.bind("resize/q", "client.mode.exit")

-- Session
bind("w", "session.switch")

-- Misc
bind("shift+;", "client.palette.toggle") -- :
bind("shift+/", "client.find.open") -- ?

-- Claude Code: pick idle sessions that run an older version than the
-- installed one, and type /restart into them.
local terminal = "com.superlogical.terminal"

-- The version a pane's Claude Code runs, or nil when it is not waiting with
-- an empty input box.
local function waiting_claude_version(pane)
  local status = rex.block.call(terminal, "program_status", pane) or {}
  local claude = (status.records or {})[1] or {}
  if claude.app ~= "claude-code" or (claude.state ~= "idle" and claude.state ~= "done") then return end
  -- Rex keeps the last status after Claude Code has exited.
  if rex.block.call(terminal, "process", pane).last_exit then return end
  local screen = rex.block.call(terminal, "format", {
    session_id = pane.session_id, block_id = pane.block_id, format = "vt", trim = true,
  }).content
  -- Hints and suggested prompts are dim. Drop them, so that only text the
  -- user typed is left after the prompt mark (and its no-break space).
  screen = screen:gsub("\27%[2m.-\27%[0m", ""):gsub("\27%[[%d;]*m", "")
  if screen:find("\n❯[\194\160 ]*\r?\n") then return claude.owner.name end
end

-- The newest Claude Code installed on the pane's machine, which may not be
-- the machine this action runs on.
local function installed_claude_version(pane)
  local function sort_key(version) return (version:gsub("%d+", function(n) return ("%09d"):format(n) end)) end
  local versions = rex.block.call(terminal, "list_dir", {
    session_id = pane.session_id, block_id = pane.block_id, path = "~/.local/share/claude/versions", files = true,
  }).entries
  local newest = "0"
  for _, entry in ipairs(versions or {}) do
    if sort_key(entry.name) > sort_key(newest) then newest = entry.name end
  end
  return newest
end

rex.action{
  name = "restart_claude_sessions",
  title = "Restart Claude Code Sessions",
  description = "Type /restart into idle Claude Code panes that an installed update has not reached",
  keywords = "claude update restart",
  run = function()
    local items = {}
    for _, session in ipairs(rex.call("session.list").sessions) do
      local id = session.session_id
      local tabs = {}
      for _, window in ipairs(rex.session.view{ session_id = id }.windows) do
        tabs[window.window_id] = window.label
      end
      for _, block in ipairs(rex.session.list_blocks{ session_id = id }.blocks) do
        local pane = { session_id = id, block_id = block.block_id }
        local version = block.creator_name == terminal and waiting_claude_version(pane)
        local installed = version and installed_claude_version(pane)
        if version and version ~= installed then
          items[#items + 1] = {
            id = rex.json.encode(pane), title = tabs[block.window_id], detail = version .. " -> " .. installed, selected = true,
          }
        end
      end
    end
    if #items == 0 then error("no waiting Claude Code session is outdated", 0) end
    local chosen = rex.ui.pick{ title = "Restart Claude Code", confirm = "Restart", items = items, multiple = true }
    for _, id in ipairs(chosen or {}) do
      local pane = rex.json.decode(id)
      pane.data = "/restart\r"
      rex.block.call(terminal, "write", pane)
    end
    return chosen
  end,
}

-- lazygit: open it in a popup, in the directory of the focused pane
rex.action{
  name = "lazygit",
  title = "Open lazygit",
  run = function(ctx)
    local process = rex.block.call(terminal, "process", { session_id = ctx.session_id, block_id = ctx.block_id }) or {}
    local _, err = rex.session.new_layer{
      bounds = { 0.05, 0.05, 0.9, 0.9 },
      focus = true,
      layout = rex.layout.block{
        flavor = terminal .. ".shell",
        -- An interactive shell, so that lazygit gets EDITOR from ~/.zshrc
        options = { command = { "zsh", "-ic", "lazygit" }, cwd = (process.foreground or {}).cwd },
      },
    }
    if err ~= nil then error(err, 0) end
  end,
}
bind("g", "lazygit")
