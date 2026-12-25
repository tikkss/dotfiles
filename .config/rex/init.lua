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
-- Instead of the built-in Activity. The action is defined at the bottom.
rex.bind("alt+.", "switch_activity")
rex.bind("cmd+.", "switch_activity") -- Command+. on Mac

-- Misc
bind("shift+;", "client.palette.toggle") -- :
bind("shift+/", "client.find.open") -- ?
bind("shift+z", "zen") -- Z. The action is defined at the bottom.
-- Leave cmd+r to nvim, which runs the last tests again. The default refreshes the sessions.
-- Rex for Windows binds nothing to cmd+r, and reports unbinding it as a problem.
local windows = package.config:sub(1, 1) == "\\" -- the directory separator
if not windows then rex.unbind("cmd+r") end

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

-- Activity: pick another tab to go to: blocked ones first, then unread done
-- ones, then working ones, so that enter right after opening goes to the
-- tab that waits for me. Remove this and its two bindings once the
-- built-in Activity opens on that tab by itself.

-- Rex does not tell which done panes are unread, so guess. An app asks for a
-- pane's size when it shows the pane, so a request newer than the status
-- means seen. A status that came while I was on the tab has no newer request,
-- so switch_activity also remembers the statuses of the tab it is run on.
local read = {}
local function seen(pane, status)
  if read[pane.block_id] == status.updated_at then return true end
  for _, size in ipairs(rex.block.call(terminal, "size", pane).desired or {}) do
    if size.updated_at > status.updated_at then return true end
  end
end

-- The tabs to offer and where they are. It is an action of its own, so that
-- switch_activity can run it on the server that holds the sessions.
local function waiting_tabs(ctx)
  local items, tabs = {}, {}
  for _, session in ipairs(rex.call("session.list").sessions) do
    local id = session.session_id
    local windows = {}
    -- These fail for a session that the app has not joined.
    for _, window in ipairs((rex.session.view{ session_id = id } or {}).windows or {}) do
      windows[window.window_id] = window
    end
    for _, block in ipairs((rex.session.list_blocks{ session_id = id } or {}).blocks or {}) do
      local pane = { session_id = id, block_id = block.block_id }
      local window = windows[block.window_id]
      local status = ((rex.block.call(terminal, "program_status", pane) or {}).records or {})[1] or {}
      local state = window and status.state -- a detached pane has no tab to go to
      if state and window.focused_block_id == ctx.block_id then
        read[pane.block_id] = status.updated_at
      elseif state == "blocked" or state == "working" or (state == "done" and not seen(pane, status)) then
        tabs[pane.block_id] = { session_id = id, window_id = window.window_id }
        items[#items + 1] = {
          id = pane.block_id, detail = state, subtitle = session.label,
          title = (state == "done" and "⏺ " or "") .. window.label,
        }
      end
    end
  end
  return { items = items, tabs = tabs }
end

rex.action{
  name = "waiting_tabs",
  title = "List Waiting Tabs",
  description = "The tabs that Switch Activity offers",
  run = waiting_tabs,
}

rex.action{
  name = "switch_activity",
  title = "Switch Activity…",
  description = "Go to another tab that is blocked, done and unread, or working",
  keywords = "activity next blocked done unread",
  run = function(ctx)
    local rank = { blocked = 1, done = 2, working = 3 }
    local items, tabs, servers = {}, {}, {}
    local function add(found, server)
      for _, item in ipairs(found.items) do
        items[#items + 1], tabs[item.id], servers[item.id] = item, found.tabs[item.id], server
      end
    end
    if not ctx.server then add(waiting_tabs(ctx)) end
    -- The sessions of another machine. Every call from here to there takes
    -- a moment and listing takes about 40, so let its server list.
    for _, server in ipairs(rex.servers()) do
      local here = server == ctx.server
      local reply = rex.server(server).call("client.action", {
        action = "waiting_tabs", session_id = here and ctx.session_id or nil, block_id = here and ctx.block_id or nil,
      })
      if reply then add(reply.result, server) end
    end
    table.sort(items, function(a, b)
      if a.detail ~= b.detail then return rank[a.detail] < rank[b.detail] end
      return a.title < b.title
    end)
    local chosen = rex.ui.pick{ title = "Activity", items = items }
    if not chosen then return end
    local tab, host = tabs[chosen], servers[chosen] and rex.server(servers[chosen]) or rex
    -- session.select takes no pane, so focus it on the server first.
    host.session.focus_block{ session_id = tab.session_id, block_id = chosen }
    -- Let the list close first, or the app shows the tab with no pane to
    -- type in. 0.1 seconds is too short.
    rex.exec{ "sleep", "0.2" }
    rex.client.queue("session.select", tab)
  end,
}

-- Zen: show only the focused pane, without the toolbar and the pane headers.
-- The same key brings them back.
-- A pane that is still wide gets padding on both sides, down to this many
-- columns: nvim can put its 120 columns in the middle of a window of no more
-- than 214.
local zen_columns = 200
local zen = false
local zen_padding = 0
-- Rex for Windows names the settings differently, and cannot reset one.
local zen_settings = windows and {
  toolbar = { "client.setting.toolbar_behavior", "hidden", "always" },
  headers = { "client.setting.pane_header_visibility", "never", "always" },
  padding = "client.setting.pane_padding_x",
} or {
  toolbar = { "client.setting.interface.toolbar.auto_hide_toolbar", "hidden", "always_show" },
  headers = { "client.setting.interface.panes.headers", "hidden", "always_show" },
  padding = "client.setting.interface.pane_padding.horizontal",
}

rex.action{
  name = "zen",
  title = "Toggle Zen",
  description = "Show only the focused pane",
  keywords = "zen distraction free",
  args = { on = "boolean?" },
  run = function(ctx, args)
    local on = args.on
    if on == nil then on = not zen end
    rex.session.zoom_block{ block_id = ctx.block_id, zoom = on }
    if on == zen then return end
    -- nvim has a zen of its own, which puts the code in the middle. It takes
    -- F13 to turn it on and F14 to turn it off. Its title tells that it is
    -- nvim, also on WSL, where Rex does not see the processes.
    local pane = { session_id = ctx.session_id, block_id = ctx.block_id }
    local title = (rex.block.call(terminal, "title", pane) or {}).title or ""
    if title:find(" %- Nvim$") then
      local key = { session_id = ctx.session_id, block_id = ctx.block_id, data = on and "\27[25~" or "\27[26~" }
      rex.block.call(terminal, "write", key)
    end
    -- Ask the app at once, so that the pane has its new size before it is
    -- measured. If the app refuses, ask it to do the rest after this action.
    local at_once = true
    local function ask(name, values)
      if at_once then
        local _, err = rex.client.perform{ action = name, args = values }
        if err ~= nil then
          rex.log("zen: " .. name .. ": " .. tostring(err))
          at_once = false
        end
      end
      if not at_once then rex.client.queue(name, values) end
    end
    for _, setting in ipairs({ zen_settings.toolbar, zen_settings.headers }) do
      ask(setting[1], { value = setting[on and 2 or 3] })
    end
    if on and at_once then
      -- Until the pane has its new size
      rex.exec(windows and { "powershell", "-NoProfile", "-Command", "Start-Sleep 1" } or { "sleep", "0.5" })
      local size = rex.block.call(terminal, "size", pane) or {}
      local spare = (size.columns or 0) - zen_columns
      rex.log("zen: " .. tostring(size.columns) .. " columns of " .. tostring(size.cell_width_px) .. " px")
      if spare > 0 then
        zen_padding = math.floor(spare / 2) * size.cell_width_px
        ask(zen_settings.padding, windows and { increase = zen_padding } or { value = zen_padding })
      end
    elseif not on and zen_padding > 0 then
      ask(zen_settings.padding, windows and { decrease = zen_padding } or { reset = true })
      zen_padding = 0
    end
    zen = on
  end,
}
