-- Rex configuration (https://www.superlogical.com/rex/docs/customize/config)
-- Source of truth: dev-setup common/rex/init.lua, symlinked to ~/.config/rex/init.lua
-- on every machine. The Rex server reads it for its account; check with
-- `rex config check`, apply with `rex config reload`.
--
-- Machine-specific additions live in keys.lua beside this file (a symlink to
-- os/macos/rex/keys.lua on the Mac: byobu-style keys and actions). Machines
-- without one (the Linux agent box) get only what is below.

local dir = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/rex"
local keys = io.open(dir .. "/keys.lua", "r")
if keys then keys:close(); dofile(dir .. "/keys.lua") end

-- Resume Codex through the codex-rex wrapper (dev-setup/common/rex/bin), which
-- re-registers with Rex at launch. Rex's built-in codex rule stays as a
-- fallback for panes reported as plain `codex resume <uuid>`.
rex.set("resume.trust.codex_rex", {
  command = { "codex-rex", "resume", rex.match.uuid },
})
