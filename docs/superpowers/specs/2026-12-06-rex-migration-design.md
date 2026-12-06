# Herdr to Rex migration

## Intent and scope

Replace the Herdr-based environment and Issue workflow with a usable Rex-based
environment. Existing Herdr-specific tools, configuration, and procedures must
not remain prerequisites for new work after the migration. Preserve unrelated
user data and provide a safe, explicit migration path for existing installations.

## Approaches

The chosen approach is separate pull requests for the installation change,
the Herdr uninstaller, and the replacement of Issue workflow instructions.
This keeps the changes independently reviewable and lets the parent Issue track
the migration. A single pull request for all changes was considered, but would
combine installation, removal, and workflow changes into one larger review.

## Change boundaries and order

1. Issue #70: install Rex using its documented Ubuntu installation method,
   configure a personal server for the login user, and update installation and
   service instructions. Replace repository-managed Herdr systemd configuration
   with appropriate Rex setup. Do not silently destroy existing runtime data.
2. Issue #71: provide an explicit uninstaller for Herdr-specific installed
   tools and configuration. Inventory exact owned paths and services first;
   preserve unrelated files, credentials, worktrees, and agent sessions unless
   an explicit, narrowly scoped operation authorizes their removal. Include a
   preview and repeatable behavior, and document its effects and limitations.
3. Replace Herdr-dependent Issue instructions, including `herdr-task start` and
   cleanup, with a documented workflow that works without Herdr. Preserve
   dedicated worktrees, task-root boundaries, and explicit approval before
   deleting user work. Use Rex operations only where the workflow needs them;
   do not assume Rex reproduces Herdr task-state features.

The PRs should target main and avoid requiring an unmerged sibling PR. If a
dependency proves unavoidable, document it in the PR and coordinate the order.
Remove obsolete Herdr-specific policies and designs from the current tree; Git history retains them.

## Verification

Test installer dry runs and relevant service configuration without modifying the
host. Exercise the uninstaller against isolated temporary fixtures, including
absent paths and repeated execution. Check that current documentation and agent
instructions agree with actual commands and no longer require Herdr. Validate
Rex commands against current upstream documentation and report any integration
that cannot be exercised in the available environment.
