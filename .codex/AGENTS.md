# Issue task workflow (all repositories)

These instructions apply to Codex work in every repository on this VM. Use
Git worktrees directly; no terminal multiplexer is required.

## Start an Issue task

- Create a unique task root directly below `/home/takashi/work/tasks/` and a
  regular `.codex-task-root` file directly inside it. Keep task worktrees,
  clones, and agent-managed temporary files inside that root. Use another
  location only when the user explicitly requests it or a tool requires a
  system-managed temporary path.
- Create a dedicated registered, non-primary Git worktree with an attached
  feature branch below that root. Follow the repository's branch and PR rules.
- Record the Issue, repository origin, exact task root, worktree, and branch
  in the task's working context. A Rex session or other terminal can be used,
  but it is not a prerequisite for starting work.
- Keep the task root and worktree while a PR is open or may receive review
  updates. For work without a PR, wait for explicit completion confirmation.

## After a PR is merged

Switch the same repository's primary checkout to the target branch, pull with
fast-forward only, and confirm it matches the remote-tracking branch. Do not
switch a dirty checkout if that would disturb existing changes.

Before removing anything, inspect the registered worktrees and exact task root;
run `git status --short` and `git status --short --ignored` in the task worktree
and inventory task-root contents, including untracked and ignored files. Show
all proposed removals, the exact resolved task root, worktree, branch, and any
blockers to the user. Never include another task's or unmanaged resources.
Obtain explicit human approval for that exact inventory and task root. A plan
or a listed path alone does not authorize deletion. Immediately before
execution, repeat the inventory and verify it has not changed; if it has, show
the new inventory and obtain fresh approval. Remove only the approved resources
using Git's worktree commands where applicable. If cleanup stops partway,
correct the blocker, produce a fresh inventory, and request fresh approval.

Existing worktrees outside task roots, including blog-pet's `.worktrees/`, are
unmanaged. Inventory them separately and do not automatically adopt or remove
them. Previous Herdr lifecycle documentation is historical and does not govern
new Issue tasks.
