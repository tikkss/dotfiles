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

-- Copy mode: open the pane's scrollback in vim, yank copies to the clipboard
local copy_mode_script = [[
rex capture -s "$1" -b "$2" --trim | vim -R -n - \
  -c 'set clipboard=unnamed nomodified' \
  -c 'normal G' \
  -c 'nnoremap q :q!<CR>' \
  -c 'vnoremap y y:q!<CR>' \
  -c 'vnoremap <CR> y:q!<CR>'
]]

rex.action{
  name = "copy_mode",
  title = "Copy Mode",
  description = "Open the focused pane's scrollback in vim. Yank copies to the clipboard and leaves; q leaves.",
  category = "Pane",
  run = function(ctx, args)
    if ctx.block_id == nil then error("no focused pane", 0) end
    local layer, err = rex.session.new_layer{
      session_id = ctx.session_id,
      bounds = { 0.05, 0.05, 0.9, 0.9 },
      focus = true,
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        label = "copy",
        options = {
          -- Skip the login shell startup; rex and vim are on the default PATH
          shell = "none",
          command = { "/bin/sh", "-c", copy_mode_script, "copy-mode", ctx.session_id, ctx.block_id },
        },
      },
    }
    if err ~= nil then error(err, 0) end
    return layer
  end,
}
bind("[", "copy_mode")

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
