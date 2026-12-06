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

## Rex layout and parallel work

```text
Session: owner/repository
├─ Tab: #78 Parent issue
│  ├─ Pane: Codex in Issue #78 worktree
│  ├─ Pane: Codex in sub-Issue #80 worktree
│  └─ Pane: tests or logs (when needed)
└─ Tab: #79 Issue title
   ├─ Pane: Codex in Issue #79 worktree
   └─ Pane: tests or logs (when needed)
```

- Use one Rex session per repository, named `owner/repository`, and one tab
  (CLI `window`) per independent or parent Issue, named `#<number> <short
  title>`. Place each sub-Issue in a separate pane (CLI `block`) within its
  parent Issue's tab. Each Issue and sub-Issue has its own Codex pane,
  worktree and feature branch; use separate PRs. The agent may create a test
  or log pane when continuous output is useful or the user asks to see it.
  Use the relevant Issue's worktree and record the pane ID. Do not normally
  create a pane for a one-off command.
- When asked to start a different Issue from within Rex, before implementation
  inspect and create or reuse its dedicated worktree and destination: a new
  Issue tab for an independent Issue, or a separate pane in the parent tab for
  a sub-Issue. Start or resume Codex in that pane and worktree, and hand off the
  Issue, relevant context, worktree and branch. Do not reuse another Issue's
  Codex pane, rename its tab, or assume the current conversation can be moved.
  Inspect matching resources before reuse and record exact session, tab and
  task-created pane IDs; do not identify tasks by the user's focused pane.
- To divide work within a single Issue, use built-in subagents. They normally
  share the Issue worktree, so assign non-overlapping edits. If their changes
  may conflict, provide separate worktrees under the same task root and
  integrate their changes deliberately. Built-in subagents do not require
  separate Rex panes.
- Keep Issue panes and worktrees while their PRs are open or may receive review
  updates. A parent tab can contain multiple Issues; retain it while any of
  their panes is needed. Never close the shared repository session merely
  because one Issue is complete.
- Outside Rex, continue the Git worktree workflow. Do not make Rex availability
  a prerequisite for Issue work or silently target an unrelated session.
  Do not create Rex resources solely to satisfy the layout convention. If the
  user later moves the task into Rex, reuse the existing Issue worktree and
  branch, inspect or create its repository session and Issue tab or sub-Issue
  pane as above, and start or resume Codex there. Do not create a duplicate
  worktree for the same task.
  Terminals that were already open before the task are not task-owned cleanup
  targets.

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

If Rex was used, include the exact task-created tab and pane IDs and their
current running processes in the cleanup inventory and approval scope. Close
only those approved resources; preserve shared parent tabs, the repository
session, and other Issues' panes. A stale or ambiguous ID is a blocker to closing
that resource, not permission to close a replacement by name.

Existing worktrees outside task roots, including blog-pet's `.worktrees/`, are
unmanaged. Inventory them separately and do not automatically adopt or remove
them.
