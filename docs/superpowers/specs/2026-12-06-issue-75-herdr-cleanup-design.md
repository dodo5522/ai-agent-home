# Issue #75: Herdr cleanup

## Goal and scope

Remove the retired Herdr-specific entry points, Python projects, tests, and example configuration from the repository. Remove installer-test assumptions and other active references to those components. Keep the manual uninstall guide usable for existing installations, including the preservation of runtime state and worktrees.

## Approach

Delete the Herdr-only components and their dedicated tests together, then update the remaining installer checks and relevant documentation. This is preferable to deleting only entry points: the unused implementation and tests would otherwise remain in the repository. Preserve unrelated Codex and mise configuration changes in the primary checkout.

## Validation

Run the remaining installer checks and shell syntax checks, inspect the tracked-file inventory and active references for obsolete paths, and verify the resulting diff. Do not delete runtime data or run the uninstall procedure as part of this change.
