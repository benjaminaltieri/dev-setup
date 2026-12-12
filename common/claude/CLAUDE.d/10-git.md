## Git

### Merge strategy
Always prefer rebase over creating merge commits for clean history, and in general squash and merge
when merging locally (although I usually merge via GitHub). Prompt me for input when handling
non-trivial merge conflicts due to rebase. Squashing a branch in order to cleanly rebase is
acceptable if confirmed by me. For large implementations with large functional changes encapsulated
in a single branch (develop or large feature branch) you can rebase without squashing.

### Aliases (from dev-setup `common/git/gitconfig`)
- Create a branch with `git cob <name>`: it prepends `benaltieri/` to the name.
- Keep branches up to date by rebasing, not merging: `git prom` pulls with rebase from the default branch. If the rebase hits conflicts, abort and ask me to resolve them.
- `git comp` checks out the default branch and pulls in one step.
- `git au` stages tracked files only (`add -u`); use it instead of `git add .` so untracked files are not staged by accident. Use `git add` directly only for new files you created.
- My GitHub handle is `benjaminaltieri`.

### Worktrees
For working on several issues at once without context switching:

```bash
mkdir -p .trees                              # once per repo
CURRENT_BRANCH=$(git branch --show-current)
git cob issue-name                           # create the branch
git checkout "$CURRENT_BRANCH"               # back to where you were
git wta issue-name                           # worktree at .trees/issue-name
cd .trees/issue-name                         # independent checkout: commit, test, etc.

git wtr issue-name                           # remove the worktree when done
git wtrf issue-name                          # force remove (when wtr fails)
git branch -D benaltieri/issue-name          # delete the branch
```
