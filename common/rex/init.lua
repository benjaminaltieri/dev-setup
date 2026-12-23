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

-- Resume the Antigravity CLI through the agy-rex wrapper (same directory). agy
-- never reports a resume command and Rex has no built-in rule for it, so this
-- is the only way an agy pane comes back.
--
-- The wrapper carries the flags that shape a session ("keep"): a resumed agy
-- does not remember its model, mode or settings by itself. Rex also checks the
-- flags the pane was launched with against this table, and one it does not
-- find stops the pane from resuming (`flag_not_listed` in
-- `rex block call program_resume_records`). So every agy flag is here, and a
-- flag a new agy release adds has to be added too.
local one = { "drop", values = 1 }
local kept = { "keep", values = 1 }
rex.set("resume.trust.agy_rex", {
  command = { "agy-rex", "resume", rex.match.uuid },
  flags = {
    ["--model"] = kept, ["--effort"] = kept, ["--mode"] = kept, ["--agent"] = kept,
    ["--settings"] = kept, ["--add-dir"] = kept,
    ["--sandbox"] = "keep", ["--no-server"] = "keep", ["--remote-agent"] = "keep",
    ["--dangerously-skip-permissions"] = "keep",
    -- The opening prompt and the ways of picking a conversation never come back.
    ["-i"] = one, ["--prompt-interactive"] = one,
    ["-c"] = "drop", ["--continue"] = "drop",
    ["-r"] = one, ["--resume"] = one, ["--conversation"] = one,
    ["--project"] = one, ["--new-project"] = "drop",
    ["--server"] = "drop", ["--remote-control"] = "drop", ["--log-file"] = one,
    ["--disable-slash-commands"] = "drop",
  },
})
