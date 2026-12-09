# Parallel work and worktrees

## Parallelizing

- The user explicitly asked for it: parallelize sub-agents as much as possible
  rather than tackling one investigation/fix at a time. When several
  independent gaps or bugs exist (see the open items of `docs/agents/todo.md`),
  launch several forks in ONE message rather than one after the other — as long
  as they touch different functions/files with a low collision risk.

## Isolation: worktrees must target THIS repository

- `custom_plugins/breviarium.koplugin` is its own git repository (in place, like
  every `custom_plugins/*.koplugin`), not tracked by koreader.
- The Agent tool's `isolation: "worktree"` option creates a worktree of the
  repository that CONTAINS the current directory: launched from the koreader
  root, it is a worktree of the koreader repository, which does not contain
  `custom_plugins/breviarium.koplugin` at all — confirmed, agents isolated that
  way found the directory missing and could do nothing.
- Create worktrees by hand, rooted in THIS repository, before launching the
  agents:

  ```sh
  cd custom_plugins/breviarium.koplugin
  git worktree add -b agent-<topic> /tmp/breviarium-worktrees/<topic> master
  ```

- Instruction to every agent: work exclusively in that path and commit there
  (`cd /tmp/breviarium-worktrees/<topic> && git add -A && git commit`) — never
  in the shared main copy, never in the parent koreader repository.

## Limits of a worktree

- No koreader emulator build: `nix run .#test` is not possible there.
- Verify with isolated Lua probes: `luajit`, preloading the `.moon` modules via
  `require("moonscript").loadfile`, reading the real data in a local checkout
  of divinum-officium (`$DO_DIR`) — never its SQLite.

## Merge, then test

- When an agent reports a commit hash in its worktree: fetch and merge into the
  main copy, THEN run the real suite (`nix run .#test -- front breviarium`)
  there, before trusting it.

## Cleanup

- Once merged: `git worktree remove /tmp/breviarium-worktrees/<topic> --force`.
