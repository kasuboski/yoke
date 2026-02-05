# Yoke

Autonomous Elixir harness that manages a Plan → Act → Verify loop using **SQLite** and **OpenCode**.

## Overview

Yoke implements an autonomous agent loop that:
1. **Plans**: Analyzes project state and breaks down goals into tasks
2. **Acts**: Executes tasks via OpenCode AI agent
3. **Verifies**: Validates work before closing tasks

## Architecture

### Components

- **`Harness.Loop`** — Main GenServer orchestrator running the event loop every 5s
- **`Harness.Planner`** — Uses LangChain LLM to analyze task graph and generate tasks
- **`Harness.Worker`** — Claims and executes ready tasks via OpenCode
- **`Harness.Verifier`** — Runs tests and checks git diff to validate completion
- **`Harness.CLI.OpenCode`** — Wrapper for OpenCode AI agent execution

### Dependencies

- **Elixir/OTP** — GenServer supervisor tree
- **LangChain** — LLM-powered planning [elixir-langchain](https://hexdocs.pm/langchain/getting_started.html)
- **SQLite** — Task state storage (`.yoke/tasks.db`)
- **OpenCode** — AI agent worker [opencode](https://opencode.ai/)

## Installation

```bash
mix deps.get
```

## Workflow

Yoke uses an **Epic → Task** workflow where you provide high-level goals and the AI breaks them down:

### 1. Create Your Epic (The Plan)

Start by creating an epic that describes your high-level goal:

```bash
yoke add-epic \
  --title "Build Authentication System" \
  --description "## Overview
Implement a complete authentication system for our app:
- User registration with email verification
- Login/logout with JWT tokens
- Password reset flow
- OAuth integration (Google, GitHub)
- Role-based access control

## Success Criteria
- Users can register and verify email
- Users can login with JWT tokens
- Users can reset password via email
- Admin can manage user roles" \
  --priority P1 \
  --labels "feature,backend,auth"
```

For long descriptions, you can read from a file using `@filename`:

```bash
yoke add-epic --title "Build Authentication System" --description @epic.md --priority P1
```

### 2. Run the Planner

Start Yoke to analyze your epic and break it into actionable tasks:

```bash
./yoke
```

The Planner will:
- Read your epic from the database
- Analyze the requirements
- Create child tasks with appropriate metadata:
  - `issue_type`: task, bug, chore, or feature
  - `priority`: P0-P4 (Critical → Lowest)
  - `labels`: For categorization
  - `parent_id`: Links tasks to your epic
  - `estimate`: Time estimates in minutes

### 3. Autonomous Execution

Once tasks are created, Yoke automatically:

1. **Discovers ready tasks** from the database
2. **Executes tasks** via OpenCode AI agent
3. **Verifies completion** via git diff and tests
4. **Closes or reopens** tasks based on verification

### Example Task Breakdown

For the authentication epic above, the Planner will automatically create tasks like:

- **Task**: "Design JWT token structure" — Define claims, expiration, and refresh strategy
- **Task**: "Implement user registration endpoint" — POST /api/auth/register with validation and email
- **Chore**: "Set up email service integration" — Configure SendGrid/AWS SES for transactional emails

The Planner creates tasks with appropriate metadata:
- `issue_type`: task, bug, chore, or feature
- `priority`: P0-P4 (Critical → Lowest)
- `labels`: For categorization
- `parent_id`: Links tasks to your epic
- `estimate`: Time estimates in minutes

## Manual Planning (Optional)

You can also run the planner manually in IEx:

```bash
# Load environment and start IEx without the loop
iex -S mix run --no-start

# In IEx:
Harness.Planner.run()
# => {:ok, [%{"id" => "epic-...", "title" => "Design JWT token structure"}, ...]}
```

## Configuration

### Environment Variables

#### LLM Provider Configuration

- `YOKE_LLM_PROVIDER` — Active LLM provider (`openai`, `anthropic`, `grok`, `local`). Defaults to `openai`
- `OPENAI_API_KEY` — API key for OpenAI provider
- `OPENAI_API_BASE` — Custom base URL for OpenAI-compatible APIs (use for Azure, self-hosted, etc.)
- `LOCAL_LLM_ENDPOINT` — Endpoint URL for local/self-hosted LLM (default: http://localhost:11434/v1)
- `ANTHROPIC_API_KEY` — API key for Anthropic Claude provider
- `GROK_API_KEY` — API key for Grok provider
- `YOKE_LLM_TEMPERATURE` — LLM temperature (0.0-2.0). Defaults to 0.7
- `YOKE_PLANNER_VERBOSE` — Set to `true` to see LLM interactions

#### Application Configuration

- `YOKE_DB_PATH` — Path to SQLite database (default: `.yoke/tasks.db`, use `:memory:` for in-memory)
- `OPENCODE_CONFIG` — Path to worker profile (set automatically by setup script)

### Worker Profile

Requires `config/worker_profile.json`:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "permission": { "*": "allow" }
}
```

This config allows OpenCode to run without user prompts.

## Setup

```bash
# Install dependencies
mix deps.get

# Build the escript
mise run bin

# Create your first epic
yoke add-epic --title "My Project Plan" --description "Describe your goal..."

# Start the autonomous loop
./yoke
```

## Prerequisites

- **Erlang/OTP** — Required for running the escript
- **OpenCode** — AI agent worker [opencode](https://opencode.ai/)

## Tips for Effective Planning

1. **Write clear epics** — The LLM uses your epic description to understand intent
2. **Use acceptance criteria** — Add "## Acceptance Criteria" section to epics
3. **Set appropriate priority** — P0/P1 for critical work, P3/P4 for backlog
4. **Label by area** — Use labels like "frontend", "backend", "database", "api"
5. **Estimate realistically** — The planner uses estimates to understand task complexity
6. **Review generated tasks** — Tasks are stored in `.yoke/tasks.db`

## Architecture Notes

- Tasks are ready when they have no uncompleted dependencies
- The loop runs every 5 seconds (configurable via `@tick_interval` in Loop module)
- Failed verifications reopen tasks for retry
- All task metadata is stored in SQLite (`.yoke/tasks.db`)
