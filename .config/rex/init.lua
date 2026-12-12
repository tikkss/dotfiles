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

-- Claude Code: type /restart into every idle session that runs an older
-- version than the installed one. A floating pane shows what happened to
-- each, and closes on any key.
rex.action{
  name = "restart_claude_sessions",
  title = "Restart Claude Code Sessions",
  description = "Type /restart into every idle Claude Code pane that an installed update has not reached",
  keywords = "claude update restart don",
  run = function(ctx)
    local script = "~/don/bin/don restart-all; read -s -k 1 '?\n(press any key to close)'"
    -- Closing the floating pane would leave the focus on some other pane of
    -- the tab, so give it back to the pane it came from first.
    if ctx.block_id then
      script = script .. "; rex focus -s " .. ctx.session_id .. " " .. ctx.block_id
    end
    local layer, err = rex.session.new_layer{
      session_id = ctx.session_id,
      bounds = { 0.05, 0.15, 0.9, 0.5 },
      focus = true,
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        options = { command = { "zsh", "-ic", script } },
      },
    }
    if layer == nil then error(err, 0) end
    return layer
  end,
}
