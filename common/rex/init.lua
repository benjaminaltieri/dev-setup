-- Rex configuration (https://www.superlogical.com/rex/docs/customize/config)
-- Source of truth: dev-setup/rex/init.lua, symlinked to ~/.config/rex/init.lua.
--
-- Ports the byobu keys actually used (F1 help, F2 to F4 create and navigate,
-- F7 scrollback, F8 rename, F11 zoom and move) on top of Rex's own cmd-based
-- defaults, which are left in place, plus byobu's modifier+arrow navigation.
-- No cmd key is bound: cmd shortcuts stay macOS's and Rex's.
-- F6 switches hosts (byobu's F6 detached from the server; here it changes server).
--
-- Replaced Rex defaults: alt+left / alt+right (word movement in the shell)
-- now switch tabs as in byobu; alt+f / alt+b still move by word.
--
-- Deliberately NOT ported:
--   * the C-a prefix: with no prefix, ctrl+a reaches the shell again
--     (readline beginning-of-line) without the old "C-a a" dance;
--   * byobu's rarely used keys (F5 profiles, F6 detach, F9 config, F12
--     toggles, shift+F8 layout cycling, send-to-all-panes): Rex has no
--     equivalent or no need (closing the app is a detach).
--
-- Check:  rex config check     Reload: rex config reload (or F5)
-- Every key below is listed by F1, from the same table.

local KEYS = {
  -- F1: this list; pick a row to run it
  { "f1",              "keys_help",                 nil,                          "Show these key bindings" },
  { "shift+f1",        "keys_help",                 nil,                          "Show these key bindings" },

  -- F2: create
  { "f2",              "client.tab.new",            nil,                          "New tab" },
  { "shift+f2",        "pane.split",                { direction = "down" },       "Split pane, new one below" },
  { "ctrl+f2",         "pane.split",                { direction = "right" },      "Split pane, new one to the right" },
  { "ctrl+shift+f2",   "session.new",               nil,                          "New session" },

  -- F3 / F4: navigate and rearrange
  { "f3",              "client.tab.previous",       nil,                          "Previous tab" },
  { "f4",              "client.tab.next",           nil,                          "Next tab" },
  { "shift+f3",        "pane.focus_previous",       nil,                          "Previous pane" },
  { "shift+f4",        "pane.focus_next",           nil,                          "Next pane" },
  { "alt+f3",          "pane_swap_previous",        nil,                          "Swap pane with the previous one" },
  { "alt+f4",          "pane_swap_next",            nil,                          "Swap pane with the next one" },
  { "ctrl+shift+f3",   "client.tab.move",           { direction = "backward" },   "Move tab left" },
  { "ctrl+shift+f4",   "client.tab.move",           { direction = "forward" },    "Move tab right" },

  -- byobu's modifier+arrow navigation (no prefix)
  { "shift+left",      "pane.focus",                { direction = "left" },       "Focus pane to the left" },
  { "shift+right",     "pane.focus",                { direction = "right" },      "Focus pane to the right" },
  { "shift+up",        "pane.focus",                { direction = "up" },         "Focus pane above" },
  { "shift+down",      "pane.focus",                { direction = "down" },       "Focus pane below" },
  { "alt+left",        "client.tab.previous",       nil,                          "Previous tab" },
  { "alt+right",       "client.tab.next",           nil,                          "Next tab" },
  { "alt+up",          "session.previous",          nil,                          "Previous session" },
  { "alt+down",        "session.next",              nil,                          "Next session" },
  { "alt+shift+left",  "pane.resize",               { direction = "left" },       "Resize pane: move border left" },
  { "alt+shift+right", "pane.resize",               { direction = "right" },      "Resize pane: move border right" },
  { "alt+shift+up",    "pane.resize",               { direction = "up" },         "Resize pane: move border up" },
  { "alt+shift+down",  "pane.resize",               { direction = "down" },       "Resize pane: move border down" },

  -- F5: reload this file (byobu: reload profile)
  { "f5",              "client.config.reload",      nil,                          "Reload Rex config" },

  -- F6: hosts (byobu: detach from this server; here, switch to another)
  { "f6",              "client.host.switch",        nil,                          "Switch host" },

  -- F7: scrollback
  { "f7",              "pane.copy_mode.enter",      nil,                          "Copy mode (scroll and select history)" },
  { "alt+pageup",      "scrollback_page",           { to = "page_up" },           "Copy mode, one page up" },
  { "alt+pagedown",    "scrollback_page",           { to = "page_down" },         "Copy mode, one page down" },

  -- F8: rename
  { "f8",              "client.tab.rename",         nil,                          "Rename tab" },
  { "ctrl+f8",         "session.rename",            nil,                          "Rename session" },

  -- F11: zoom and move panes around
  { "shift+f11",       "pane.zoom",                 nil,                          "Zoom pane (toggle)" },
  { "alt+f11",         "pane.move_to_new_tab",      nil,                          "Break pane out into its own tab" },
  { "ctrl+f11",        "pane_join_previous_tab",    nil,                          "Join pane into the previous tab, side by side" },
  { "ctrl+shift+f11",  "pane_to_session",           nil,                          "Move pane to another session..." },
}

-- byobu alt+PgUp / alt+PgDn: enter copy mode and page in one keystroke.
rex.action{
  name = "scrollback_page", title = "Scrollback Page",
  description = "Enter copy mode (if needed) and move a page up or down.",
  category = "Panes",
  args = { to = "string" },
  run = function(ctx, args)
    rex.client.queue("pane.copy_mode.enter", {})
    rex.client.queue("pane.copy_mode.move", { to = args.to })
  end,
}

-- Panes of the focused block's window, in layout order (left to right,
-- top to bottom), the way tmux numbers them. Floating layers are skipped.
local function tiled_order(view, block_id)
  local function walk(node, out)
    if node == nil then return end
    if node.block_id then
      out[#out + 1] = node.block_id
    elseif node.split then
      walk(node.split.before, out)
      walk(node.split.after, out)
    end
  end
  for _, w in ipairs(view.windows or {}) do
    local order = {}
    for _, layer in ipairs(w.layers or {}) do
      if layer.kind == "tiled" then walk(layer.layout, order) end
    end
    for i, b in ipairs(order) do
      if b == block_id then return order, i, w end
    end
  end
  return nil
end

local function swap_with(ctx, step)
  if not ctx.block_id then error("no focused pane", 0) end
  local view, err = rex.session.view{}
  if err ~= nil then error(err, 0) end
  local order, i = tiled_order(view, ctx.block_id)
  if order == nil or #order < 2 then return end
  local j = ((i - 1 + step) % #order) + 1
  local _, serr = rex.session.swap_blocks{ block_id = ctx.block_id, other_block_id = order[j] }
  if serr ~= nil then error(serr, 0) end
end

rex.action{
  name = "pane_swap_previous", title = "Swap Pane with Previous",
  description = "byobu ctrl+F3 (alt+F3 here): exchange the focused pane with the one before it.",
  category = "Panes",
  run = function(ctx) swap_with(ctx, -1) end,
}

rex.action{
  name = "pane_swap_next", title = "Swap Pane with Next",
  description = "byobu ctrl+F4 (alt+F4 here): exchange the focused pane with the one after it.",
  category = "Panes",
  run = function(ctx) swap_with(ctx, 1) end,
}

-- byobu ctrl+F11 (join-pane -h -t :-1): the opposite of alt+F11. Move the
-- focused pane into the previous tab, side by side with that tab's focused
-- pane. A tab left empty closes, as in tmux.
rex.action{
  name = "pane_join_previous_tab", title = "Join Pane into Previous Tab",
  description = "Move the focused pane into the previous tab as a side-by-side split.",
  category = "Panes",
  run = function(ctx)
    if not ctx.block_id then error("no focused pane", 0) end
    local view, err = rex.session.view{}
    if err ~= nil then error(err, 0) end
    local _, _, win = tiled_order(view, ctx.block_id)
    if win == nil then error("the focused pane is not in a tiled layout", 0) end
    local wins = view.windows or {}
    if #wins < 2 then error("there is no other tab to join", 0) end
    local idx
    for i, w in ipairs(wins) do if w.window_id == win.window_id then idx = i end end
    local target = wins[((idx - 2) % #wins) + 1]
    local anchor = target.focused_block_id
    if anchor == nil then
      local order = {}
      for _, layer in ipairs(target.layers or {}) do
        if layer.kind == "tiled" then
          local function walk(n)
            if n == nil then return end
            if n.block_id then order[#order + 1] = n.block_id
            elseif n.split then walk(n.split.before); walk(n.split.after) end
          end
          walk(layer.layout)
        end
      end
      anchor = order[1]
    end
    if anchor == nil then error("the previous tab has no pane to join beside", 0) end
    local _, merr = rex.session.move_block{
      block_id = ctx.block_id, anchor_block_id = anchor, direction = "horizontal",
    }
    if merr ~= nil then error(merr, 0) end
    rex.session.focus_block{ block_id = ctx.block_id }
  end,
}

-- Move the focused pane, still running, into its own tab in another session.
-- Rex can only move whole windows between sessions, so a pane that shares its
-- tab is first moved into a fresh tab (beside a placeholder shell that is then
-- closed), and that tab is transferred.
rex.action{
  name = "pane_to_session", title = "Move Pane to Session...",
  description = "Move the focused pane, still running, into its own tab in another session.",
  category = "Panes",
  run = function(ctx)
    if not ctx.block_id then error("no focused pane", 0) end
    local list, err = rex.call("session.list", {})
    if err ~= nil then error(err, 0) end
    local items = {}
    for _, s in ipairs(list.sessions or {}) do
      if s.session_id ~= ctx.session_id then
        items[#items + 1] = { id = s.session_id, title = s.label or s.session_id, icon = "terminal" }
      end
    end
    items[#items + 1] = { id = "__new__", title = "New session...", icon = "plus" }
    local target = rex.ui.pick{ title = "Move pane to session", items = items }
    if target == nil then return end
    if target == "__new__" then
      local name = rex.ui.input{ title = "New session name" }
      if name == nil or name == "" then return end
      local created, cerr = rex.call("session.create", { label = name })
      if cerr ~= nil then error(cerr, 0) end
      target = created.session_id
    end

    local view, verr = rex.session.view{}
    if verr ~= nil then error(verr, 0) end
    local order, _, win = tiled_order(view, ctx.block_id)
    if win == nil then error("the focused pane is not in a tiled layout", 0) end
    local window_id = win.window_id
    if #order > 1 then
      local w, werr = rex.session.new_window{
        focus = false,
        layout = rex.layout.block{ flavor = "com.superlogical.terminal.shell" },
      }
      if werr ~= nil then error(werr, 0) end
      local placeholder = w.block_ids[1]
      local _, merr = rex.session.move_block{ block_id = ctx.block_id, anchor_block_id = placeholder }
      if merr ~= nil then error(merr, 0) end
      rex.call("block.close", { session_id = ctx.session_id, block_id = placeholder })
      window_id = w.window_id
    end
    local _, terr = rex.call("session.transfer_window", {
      session_id = ctx.session_id, window_id = window_id, to_session_id = target, focus = true,
    })
    if terr ~= nil then error(terr, 0) end
  end,
}

-- F1: byobu's help page, as a picker. Choosing a row runs it.
rex.action{
  name = "keys_help", title = "Show My Key Bindings",
  description = "List the bindings from init.lua; choose one to run it.",
  category = "Help",
  run = function(ctx)
    local items = {}
    for i, k in ipairs(KEYS) do
      if k[2] ~= "keys_help" then
        items[#items + 1] = { id = tostring(i), title = k[4], detail = k[1] }
      end
    end
    items[#items + 1] = { id = "palette", title = "All Rex actions and shortcuts (command palette)", detail = "shift+cmd+p" }
    local pick = rex.ui.pick{ title = "Key bindings", items = items }
    if pick == nil then return end
    if pick == "palette" then rex.client.queue("client.palette.toggle", {}) return end
    local k = KEYS[tonumber(pick)]
    if k[2]:find(".", 1, true) then
      rex.client.queue(k[2], k[3] or {})
    else
      rex.invoke(k[2], k[3] or {})
    end
  end,
}

for _, k in ipairs(KEYS) do
  if k[3] then rex.bind(k[1], k[2], k[3]) else rex.bind(k[1], k[2]) end
end

-- Resume Codex through the codex-rex wrapper (dev-setup/common/rex/bin), which
-- re-registers with Rex at launch. Rex's built-in codex rule stays as a
-- fallback for panes reported as plain `codex resume <uuid>`.
rex.set("resume.trust.codex_rex", {
  command = { "codex-rex", "resume", rex.match.uuid },
})
