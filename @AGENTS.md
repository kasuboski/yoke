# Agent Instructions

This project uses **Yoke** for issue tracking - a native Elixir task tracker with SQLite storage.

## Quick Reference

```bash
mix deps.get                    # Install dependencies
mix yoke.add_epic               # Add a new epic
mix yoke.loop                   # Start the autonomous loop
iex -S mix                      # Interactive shell with Yoke.Tasks available
```

## Yoke Tasks API

Tasks are stored in `.yoke/tasks.db`. Use the `Yoke.Tasks` module:

```elixir
Yoke.Tasks.ready()              # Get available tasks
Yoke.Tasks.details("task-123")  # Get task details
Yoke.Tasks.create(title, desc, parent_id, opts)  # Create task
Yoke.Tasks.close("task-123")    # Close a task
Yoke.Tasks.add_labels("task-123", ["bug"])  # Add labels
```

## Landing the Plane (Session Completion)

**When ending a work session**, you MUST complete ALL steps below. Work is NOT complete until `git push` succeeds.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create issues for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **PUSH TO REMOTE** - This is MANDATORY:
    ```bash
    git pull --rebase
    git push
    git status  # MUST show "up to date with origin"
    ```
5. **Clean up** - Clear stashes, prune remote branches
6. **Verify** - All changes committed AND pushed
7. **Hand off** - Provide context for next session

**CRITICAL RULES:**
- Work is NOT complete until `git push` succeeds
- NEVER stop before pushing - that leaves work stranded locally
- NEVER say "ready to push when you are" - YOU must push
- If push fails, resolve and retry until it succeeds

