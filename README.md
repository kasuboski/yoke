# Yoke

Autonomous Elixir harness that manages a Plan → Act → Verify loop using **Beads** and **OpenCode**.

## Overview

Yoke implements an autonomous agent loop that:
1. **Plans**: Analyzes project state and breaks down goals into tasks
2. **Acts**: Executes tasks via OpenCode AI agent
3. **Verifies**: Validates work before closing tasks

## Architecture

### Components

- **`Harness.Loop`** — Main GenServer orchestrator running the event loop every 5s
- **`Harness.Planner`** — Uses LangChain LLM to analyze Beads graph and generate tasks
- **`Harness.Worker`** — Claims and executes ready tasks via OpenCode
- **`Harness.Verifier`** — Runs tests and checks git diff to validate completion
- **`Harness.CLI.Beads`** — Wrapper for Beads CLI task graph commands
- **`Harness.CLI.OpenCode`** — Wrapper for OpenCode AI agent execution

### Dependencies

- **Elixir/OTP** — GenServer supervisor tree
- **LangChain** — LLM-powered planning [elixir-langchain](https://hexdocs.pm/langchain/getting_started.html)
- **Beads** — Task graph state management [beads](https://github.com/steveyegge/beads)
- **OpenCode** — AI agent worker [opencode](https://opencode.ai/)

## Installation

```bash
mix deps.get
```

Generate permissive worker config for OpenCode:

```bash
mix run setup_config.exs
```

## Usage

Start the autonomous loop:

```bash
mix run --no-halt
```

The loop will:
1. Check `bd ready --json` for tasks
2. If empty, invoke Planner to analyze `bd export --json` and create tasks
3. Execute next ready task via `opencode run`
4. Verify via git diff and tests
5. Close or fail task in Beads

## Configuration

Requires `config/worker_profile.json`:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "permission": { "*": "allow" },
}
```

## CLI Requirements

- `bd` — Beads CLI for task management
- `opencode` — OpenCode CLI for AI agent execution
