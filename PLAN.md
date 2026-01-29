This implementation plan provides the architecture for an autonomous Elixir harness that manages a "Ralph Wiggum" loop (Plan → Act → Verify) using **Beads** and **OpenCode**.

### 1. Project Overview & Configuration

**Project Name**: `LoopHarness`
**Stack**: Elixir (Supervisor/GenServer), LangChain (Planner), OpenCode (Worker/Verifier), Beads (State).

#### Configuration Strategy
To ensure the `opencode` CLI runs without user prompts, we generate a strictly permissive configuration file.

**`config/worker_profile.json`**
```json
{
  "$schema": "https://opencode.ai/config.json",
  "permission": {
    "*": "allow"
  }
}
```
*   *Note*: The `interactive` key does not exist. Non-interactive behavior is enforced by the `opencode run [message]` command structure and the `"permission": "allow"` config.

---

### 2. Module Architecture

#### A. CLI Wrappers (`lib/harness/cli/`)
These modules abstract the external tools, handling strict JSON parsing and command execution.

**`Harness.CLI.Beads`**
*   **Purpose**: Interface with the Beads task graph.
*   **Key Functions**:
    *   `ready() :: {:ok, [Task]}`: Runs `bd ready --json`. Parses the list of ready tasks.
    *   `export() :: {:ok, Graph}`: Runs `bd export --json` to get the full project context for the Planner.
    *   `create(title, description, parent_id \\ nil)`: Runs `bd create`.
    *   `update(id, attrs)`: Runs `bd update <id> ...` (e.g., changing status or assigning).
    *   `details(id)`: Runs `bd show <id> --json`. Used to fetch acceptance criteria.
    *   `close(id)`: Runs `bd update <id> --status closed`.

**`Harness.CLI.OpenCode`**
*   **Purpose**: Execute the AI Agent.
*   **Key Functions**:
    *   `run(prompt, opts \\ [])`:
        *   Sets `OPENCODE_CONFIG` to the path of `worker_profile.json`.
        *   Executes `System.cmd("opencode", ["run", prompt], stderr_to_stdout: true)`.
        *   Returns `{:ok, output}` or `{:error, reason}`.

#### B. The Brain (`Harness.Planner`)
*   **Dependencies**: `LangChain`.
*   **Role**: Analyzes the project state when no work is ready or upon request.
*   **Logic**:
    1.  **Observe**: Call `Beads.export()` to get the current graph.
    2.  **Think**: Send the graph to an LLM with a System Prompt:
        > "You are the Project Planner. Analyze the Beads graph. Break down high-level goals into small, actionable coding tasks. Use `create_task` to populate the graph."
    3.  **Act**: Execute the tool calls returned by the LLM (e.g., `Beads.create(...)`).

#### C. The Hands (`Harness.Worker`)
*   **Role**: Picks up a task and executes it blindly.
*   **Logic**:
    1.  **Claim**: Selects the highest priority task from `Beads.ready()`.
    2.  **Context Injection**: Constructs a prompt using the Beads injection syntax:
        ```text
        You are a software engineer. Complete the following task:
        !bd show <task_id> --json
        
        Analyze the requirements, then write the code and tests.
        Do not ask for permission. Just do it.
        ```
    3.  **Execute**: Calls `OpenCode.run(prompt)`.

#### D. The Eyes (`Harness.Verifier`)
*   **Role**: Ensures the Worker actually completed the task before closing it.
*   **Logic**:
    1.  **Prompt**:
        ```text
        I just attempted to fix task <task_id>.
        !bd show <task_id> --json
        
        Verify the work.
        1. Check the git diff.
        2. Run relevant tests.
        3. If successful, output "VERIFIED".
        4. If failed, output "FAILED: <reason>".
        ```
    2.  **Execute**: Calls `OpenCode.run(verify_prompt)`.
    3.  **Decision**:
        *   **VERIFIED**: Call `Beads.close(task_id)`.
        *   **FAILED**: Call `Beads.update(task_id, comment: "Verification failed: <reason>")`.

---

### 3. The Orchestrator (`Harness.Loop`)

This `GenServer` acts as the main event loop.

**`lib/harness/loop.ex`**

```elixir
defmodule Harness.Loop do
  use GenServer

  # Interval in ms
  @tick_interval 5000 

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  def init(state) do
    schedule_tick()
    {:ok, state}
  end

  def handle_info(:tick, state) do
    run_cycle()
    schedule_tick()
    {:noreply, state}
  end

  defp run_cycle do
    # 1. PLAN: If no work is ready, ask the Planner to generate some
    if Enum.empty?(CLI.Beads.ready()) do
      IO.puts("🕵️ Planner: Analyzing project state...")
      Harness.Planner.run()
    end

    # 2. WORK: Pick up the next ready task
    case CLI.Beads.ready() do
      [] -> 
        IO.puts("💤 No tasks ready.")
      
      [task | _] ->
        IO.puts("👷 Worker: Starting task #{task.id}...")
        
        # Run the Worker
        case Harness.Worker.execute(task) do
          {:ok, _output} ->
            IO.puts("👮 Verifier: Checking task #{task.id}...")
            
            # Run the Verifier
            case Harness.Verifier.verify(task) do
              :ok -> 
                IO.puts("✅ Task #{task.id} Closed.")
              {:error, reason} -> 
                IO.puts("❌ Task #{task.id} Failed: #{reason}")
            end
            
          {:error, err} ->
            IO.puts("💥 Worker execution failed: #{inspect(err)}")
        end
    end
  end

  defp schedule_tick, do: Process.send_after(self(), :tick, @tick_interval)
end
```

### 4. Implementation Steps

1.  **Setup**:
    *   Initialize `mix new loop_harness --sup`.
    *   Add `{:langchain, "~> 0.3.0"}` and `{:jason, "~> 1.4"}` to `deps`.
2.  **Config Generation**:
    *   Create a setup script that writes `config/worker_profile.json` using the schema defined above.
3.  **CLI Wrapper Implementation**:
    *   Implement `Harness.CLI.Beads` and verify it against your local `bd` install.
    *   Implement `Harness.CLI.OpenCode` and test a simple `echo "hello"` prompt.
4.  **Planner Integration**:
    *   Connect LangChain to `CLI.Beads` via a Tool definition.
5.  **Loop Construction**:
    *   Wire up the `GenServer` and start the autonomous loop.

This plan ensures separation of concerns, uses the correct CLI flags for `opencode` and `beads`, and establishes a robust verification step to prevent the agent from "hallucinating" success.
