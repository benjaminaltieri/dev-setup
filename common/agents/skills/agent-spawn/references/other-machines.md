# Workers on another machine

Spawn, watch and message an agent on another of Ben's machines through its Rex server, and get the work back as a git branch. There is no shared filesystem: Rex carries control and status, git carries results.

Use it when the work needs the other machine (macOS or Linux only tools, its hardware, a project that lives there) or when Ben asks. Otherwise spawn here: a remote worker is slower to watch and harder to help.

## Before you spawn

```sh
rex hosts check            # the label to use, and whether it answers
```

- **The `machine-context` skill (Access) has the facts for this pair of machines:** the host label, where repos live there, when it sleeps. If the list is empty or the host is `not reachable`, tell Ben. Never run the work here instead without saying so.
- **Always name the host with `-S <label>`,** in `rex`, `agent-status` and `agent-msg` alike. Do not use `REX_SERVER`: it does not take labels, and Rex's guide warns that it can fall back to the local server.
- **Paths are the other machine's.** The same repo can sit in a different folder. Check it is the same project: `git remote get-url origin` on both sides.
- `$REX_BLOCK` means nothing there. Use the session and block IDs that the `-S` commands return.
- An agent there runs as Ben on that machine. Do not widen its access (keys, sudo, sharing settings) to finish a task.

## Hand over

One writer per branch: the worker gets its own branch in its own worktree, so Ben's checkout there is not touched. Push the base first, since the worker starts from what is on origin.

```sh
host=mac
repo=/Users/ben/github/benjaminaltieri/<repo>     # absolute path THERE
name=<task>                                       # branch benaltieri/<task>, worktree .trees/<task>
base=origin/<branch you pushed>
prompt=<prompt-file>                              # a file HERE

git push -u origin HEAD

# 1. A session there for the workstream, in the repo. Its first pane is a shell.
j=$(rex -S "$host" new "$name" -c "$repo" --json) &&
sid=$(jq -er '.session_id' <<<"$j") && block=$(jq -er '.initial_windows[0].block_ids[0]' <<<"$j")

# 2. The worktree. --wait returns the exit status; on failure, read the pane it printed.
rex -S "$host" run -s "$sid" --label setup --keep-open --focus=false --json --wait -- \
  sh -c 'cd -- "$1" && git fetch -q origin && git worktree add --no-track -b "benaltieri/$2" ".trees/$2" "$3" && mkdir -p ".trees/$2/prompts"' \
  sh "$repo" "$name" "$base"

# 3. The prompt file.
rex cp -s "$sid" "$prompt" "$host:$repo/.trees/$name/prompts/$name.md"

# 4. Start the worker in the shell pane.
rex -S "$host" send -b "$block" "cd .trees/$name && export CC_SESSION_COLOR=on && cldp prompts/$name.md --model opus --effort high" &&
rex -S "$host" send-key -b "$block" enter
```

- `new -c` with a folder that does not exist starts in the home folder **without an error**, which is why step 2 runs `cd` itself and must succeed before step 4.
- Codex and agy: the same steps with `codex-rex` or `agyp` in step 4, and the model flags from SKILL.md. Leave out `CC_SESSION_COLOR` for reviewers.
- **Trust prompts are still Ben's.** `agent-status -S <host>` shows them as `blocked`, or the agent never appears; tell him which machine and session is waiting.

**What the prompt must say,** because the worker cannot see your files or ask you cheaply:

- the task, the files that matter, and what "done" means, including the checks to run
- its branch, and to **commit and push it** (`git push -u origin HEAD`), but not to open a PR or merge
- to leave `prompts/` out of its commits
- to end with a short report: the pushed commit, what it ran and the results, anything left open

## Watch and message

```sh
agent-status -S mac -s "$sid"                       # state, and the question if blocked
agent-msg -S mac --wait --tail 40 "$block" "..."    # Codex, agy, or a Claude that ListAgents does not show
rex -S mac capture -b "$block" --trim | tail -n 80  # what is on its screen
```

- Each `agent-status -S` takes a few seconds, so poll every 30 seconds or more, or follow `rex -S mac events -s "$sid" --json`.
- **Message a Claude worker natively first, through Rex second:**
  1. Run `ListAgents`. If the worker is listed, use `SendMessage`. It is listed only when Remote Control is on in both sessions **and** both are signed in to the same Claude account.
  2. If it is not listed, use `agent-msg -S <host>`. It works whatever the account, and needs no Remote Control.
  - Pick one path per message. A `SendMessage` to another machine can wait there for Ben's approval with nothing reported back, so if no answer comes, look at the pane (`rex -S <host> capture`) before sending it again through Rex.
  - Different accounts can be deliberate, since each has its own usage limits. Do not change a login or turn on Remote Control just to be able to message; `machine-context` says what is intended.
- `agy-reply` reads a local transcript, so run it on that machine.
- **If the host drops off** (a laptop asleep, or off the network), `-S` commands fail but the session is still there: check again later. Do not start a second worker.

## Take the work back

```sh
git fetch origin "benaltieri/$name"
git log --oneline "HEAD..origin/benaltieri/$name"
git diff "HEAD...origin/benaltieri/$name"
```

Compare the tip with the commit the worker reported, read the diff, and run the checks **here** too: passing on one OS says little about the other. Then bring it in (`git merge --ff-only`, or cherry-pick). Treat the worker's report as a claim, not a result.

Files that do not belong in git go through `rex cp` (`mac:path` is relative to the home folder there, and it overwrites without asking).

When the work is in and Ben agrees, remove only what you created: `git worktree remove .trees/<task>` there, the branch, and `rex -S mac kill <sid>`.
