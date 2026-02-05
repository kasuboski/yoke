defmodule Harness.Planner do
  @moduledoc """
  Planner component for analyzing the task graph and generating tasks.

  Uses LangChain LLM to analyze the project state and create tasks as needed.
  The LLM is given a `create_task` tool that it can call to add tasks to the graph.

  Supports full metadata including issue types, priorities, labels,
  assignees, design notes, acceptance criteria, and time estimates.
  """

  # Compile-time check for test mode (Mix not available at runtime in escripts)
  @test_mode Mix.env() == :test

  # Dialyzer: Test support modules are not available in production, but code
  # is guarded by @test_mode compile-time check
  @dialyzer {:nowarn_function, plan_epic: 2, analyze_and_create_tasks: 1}

  alias LangChain.Chains.LLMChain
  alias LangChain.Function
  alias LangChain.Message

  @doc """
  Analyzes the task graph and generates tasks if needed.

  ## Examples

      iex> Yoke.Tasks.Database.reset!()
      iex> Harness.TestSupport.LLMMock.expect("Analyze the task graph", {:ok, "No new tasks needed"})
      iex> Harness.Planner.run()
      {:ok, []}

  """
  def run do
    with {:ok, graph} <- Yoke.Tasks.export(),
         {:ok, created_tasks} <- analyze_and_create_tasks(graph) do
      {:ok, created_tasks}
    else
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Plans tasks for a specific epic.

  Creates child tasks under the epic, updates epic status to in_progress,
  and adds yoke-planned label.

  ## Examples

      iex> epic = %{"id" => "epic-1", "title" => "Build API", "description" => "..."}
      iex> Harness.Planner.plan_epic(epic)
      {:ok, [%{"id" => "task-1"}, %{"id" => "task-2"}]}

  """
  @max_planning_retries 2

  def plan_epic(epic, attempt \\ 1) do
    epic_id = epic["id"]
    labels = epic["labels"] || []

    if "yoke-planned" in labels do
      {:ok, :already_planned}
    else
      system_prompt = build_epic_planning_prompt(epic, attempt)

      {:ok, created_tasks} = Agent.start_link(fn -> [] end)
      {:ok, tool_errors} = Agent.start_link(fn -> [] end)

      create_task_fn = build_epic_create_task_function(created_tasks, tool_errors, epic_id)

      verbose = Application.get_env(:yoke, :planner_verbose, false)

      try do
        log(verbose, "Planning epic #{epic_id} (attempt #{attempt}/#{@max_planning_retries})...")

        result =
          if @test_mode do
            prompt = "Plan tasks for epic #{epic_id}"

            case Harness.TestSupport.LLMMock.mock_chain_run_with_tools(
                   prompt,
                   [create_task_fn],
                   nil
                 ) do
              {:ok, response} ->
                log(verbose, "LLM response (test): #{inspect(response)}")
                tasks = Agent.get(created_tasks, & &1)
                errors = Agent.get(tool_errors, & &1)
                {:ok, tasks, errors, true}

              {:error, reason} ->
                {:error, reason}
            end
          else
            case run_llm_chain(system_prompt, create_task_fn, epic_id) do
              {:ok, _chain, response_received} ->
                tasks = Agent.get(created_tasks, & &1)
                errors = Agent.get(tool_errors, & &1)
                {:ok, tasks, errors, response_received}

              {:error, reason} ->
                {:error, reason}
            end
          end

        case result do
          {:ok, tasks, errors, response_received} ->
            log(
              verbose,
              "Tasks created: #{length(tasks)}, Errors: #{length(errors)}, Response received: #{response_received}"
            )

            if length(tasks) == 0 do
              error_msg =
                cond do
                  not response_received ->
                    "No response from LLM. The API call may have failed or timed out."

                  length(errors) > 0 ->
                    "No tasks created. Tool errors: #{Enum.join(errors, "; ")}"

                  true ->
                    "No tasks created. The LLM responded but did not invoke the create_task tool."
                end

              if attempt < @max_planning_retries do
                log(true, "⚠️  Epic planning failed for #{epic_id}: #{error_msg}")
                plan_epic(epic, attempt + 1)
              else
                log(
                  true,
                  "❌ Epic planning failed for #{epic_id} after #{@max_planning_retries} attempts: #{error_msg}"
                )

                {:error, error_msg}
              end
            else
              finalize_epic_planning(epic_id, tasks, verbose)
            end

          {:error, reason} ->
            if attempt < @max_planning_retries do
              log(
                true,
                "⚠️  LLM chain failed for epic #{epic_id}: #{inspect(reason)}. Retrying..."
              )

              plan_epic(epic, attempt + 1)
            else
              log(
                true,
                "❌ LLM chain failed for epic #{epic_id} after #{@max_planning_retries} attempts: #{inspect(reason)}"
              )

              {:error, reason}
            end
        end
      after
        Agent.stop(created_tasks)
        Agent.stop(tool_errors)
      end
    end
  end

  defp finalize_epic_planning(epic_id, tasks, verbose \\ false) do
    log(verbose, "Finalizing epic #{epic_id} with #{length(tasks)} tasks...")

    with {:ok, _} <- Yoke.Tasks.update_status(epic_id, "in_progress"),
         {:ok, _} <- Yoke.Tasks.add_labels(epic_id, ["yoke-planned"]) do
      log(true, "✅ Epic #{epic_id} planned with #{length(tasks)} tasks")
      {:ok, Enum.reverse(tasks)}
    else
      {:error, reason} = error ->
        log(true, "❌ Failed to finalize epic #{epic_id}: #{inspect(reason)}")
        error
    end
  end

  defp log(verbose, message) do
    if verbose || Application.get_env(:yoke, :planner_verbose, false) do
      IO.puts("[Planner] #{message}")
    end
  end

  @dialyzer {:nowarn_function, analyze_and_create_tasks: 1}

  defp analyze_and_create_tasks(graph) do
    graph_json = Jason.encode!(graph)

    system_prompt = build_system_prompt(graph_json)

    # Track created tasks for the response
    # Use anonymous agent (no name) to avoid conflicts in tests
    {:ok, created_tasks} = Agent.start_link(fn -> [] end)

    create_task_fn = build_create_task_function(created_tasks)

    # Use mock in test environment, real LLM in production
    try do
      if @test_mode do
        # In test mode, use the mock with tool support
        prompt = "Analyze the task graph"

        case Harness.TestSupport.LLMMock.mock_chain_run_with_tools(
               prompt,
               [create_task_fn],
               nil
             ) do
          {:ok, _response} ->
            tasks = Agent.get(created_tasks, & &1)
            {:ok, Enum.reverse(tasks)}

          {:error, reason} ->
            {:error, reason}
        end
      else
        # In production, use actual LangChain
        case run_llm_chain(system_prompt, create_task_fn) do
          {:ok, _chain, _response_received} ->
            tasks = Agent.get(created_tasks, & &1)
            {:ok, Enum.reverse(tasks)}

          {:error, reason} ->
            {:error, reason}
        end
      end
    after
      Agent.stop(created_tasks)
    end
  end

  defp build_epic_planning_prompt(epic, attempt \\ 1) do
    epic_id = epic["id"]
    title = epic["title"]
    description = epic["description"]
    acceptance = epic["acceptance"] || ""

    urgency = if attempt > 1, do: "🚨 CRITICAL RETRY ATTEMPT #{attempt}: ", else: ""

    """
    #{urgency}You are the Epic Planner. Your #{urgency}job is to break down this epic into specific, actionable tasks by USING THE create_task TOOL.

    ⚠️  #{if attempt > 1, do: "⚠️ ⚠️ ⚠️ ATTENTION: Previous attempts failed to create tasks. You MUST call the create_task tool. Do not just describe tasks - CREATE them. ⚠️ ⚠️ ⚠️", else: "IMPORTANT: You MUST actually call the create_task tool for each task. Do not just list or describe tasks in text - actually invoke the tool to create them."}

    Epic Details:
    - ID: #{epic_id}
    - Title: #{title}
    - Description: #{description}
    - Acceptance Criteria: #{acceptance}

    Your Requirements:
    1. Create 3-10 specific, actionable tasks that break down this epic
    2. Each task should be small and focused (ideally 30-120 minutes of work)
    3. You MUST call the create_task tool for EACH task you want to create
    4. Tasks will automatically have parent_id set to "#{epic_id}"
    5. Ensure tasks cover ALL acceptance criteria
    6. Order tasks logically (dependencies first)

    For each task you create via the tool:
    - Title: Clear, actionable (e.g., "Implement user login endpoint")
    - Description: Detailed explanation of what to do
    - Priority: P1 for critical path, P2 for standard (default)
    - Acceptance: Specific criteria for this task
    - Estimate: Realistic time in minutes (e.g., 60 for 1 hour)

    FAILURE MODE: If you do not call the create_task tool, no tasks will be created and the epic planning will fail. Do not just describe tasks - CREATE them using the tool.

    After you have called create_task for all tasks, your work is done.
    """
  end

  defp build_epic_create_task_function(created_tasks, tool_errors, epic_id) do
    Function.new!(%{
      name: "create_task",
      description:
        "Create a new task under the epic. You MUST call this tool to create tasks. Do not just describe tasks - actually create them using this tool.",
      parameters_schema: %{
        type: "object",
        properties: %{
          title: %{
            type: "string",
            description: "The title of the task - clear and actionable"
          },
          description: %{
            type: "string",
            description: "A detailed description of what needs to be done"
          },
          priority: %{
            type: "string",
            description: "Priority level: P0-P4",
            enum: ["P0", "P1", "P2", "P3", "P4"],
            default: "P2"
          },
          labels: %{
            type: "array",
            items: %{type: "string"},
            description: "List of labels"
          },
          assignee: %{
            type: ["string", "null"],
            description: "The assignee for the task"
          },
          design: %{
            type: ["string", "null"],
            description: "Design notes"
          },
          acceptance: %{
            type: ["string", "null"],
            description: "Acceptance criteria"
          },
          notes: %{
            type: ["string", "null"],
            description: "Additional notes"
          },
          estimate: %{
            type: ["integer", "null"],
            description: "Time estimate in minutes (30-120 for most tasks)"
          }
        },
        required: ["title", "description"]
      },
      function: fn args, _context ->
        title = args["title"]
        description = args["description"]

        verbose = Application.get_env(:yoke, :planner_verbose, false)

        log(verbose, "Creating task '#{title}' under epic #{epic_id}...")

        opts = [
          issue_type: "task",
          priority: args["priority"],
          labels: args["labels"],
          assignee: args["assignee"],
          design: args["design"],
          acceptance: args["acceptance"],
          notes: args["notes"],
          estimate: args["estimate"]
        ]

        opts = Enum.reject(opts, fn {_k, v} -> is_nil(v) end)

        case Yoke.Tasks.create(title, description, epic_id, opts) do
          {:ok, task} ->
            task_id = task["id"] || task["title"]
            log(verbose, "✅ Task created: #{task_id}")
            Agent.update(created_tasks, fn tasks -> [task | tasks] end)
            {:ok, "Task created: #{task_id}"}

          {:error, reason} ->
            error_msg = "Failed to create task '#{title}': #{inspect(reason)}"
            log(true, "❌ #{error_msg}")
            Agent.update(tool_errors, fn errors -> [error_msg | errors] end)
            {:error, error_msg}
        end
      end
    })
  end

  defp build_system_prompt(graph_json) do
    """
    You are the Project Planner. Analyze the task graph and determine what issues need to be created.

    Current graph state:
    #{graph_json}

    Your job is to:
    1. Analyze the current graph to understand the project state
    2. Identify gaps or missing actionable issues
    3. Break down high-level goals into epics and tasks
    4. Use the create_task tool to add new issues when needed

    ## Epic→Task Workflow

    When creating work items, use a hierarchical structure:

    1. **Epics**: High-level goals or large features that span multiple tasks
       - Set issue_type to "epic"
       - Use high priority (P0 or P1) for critical epics
       - Provide a clear overview in the description
       - Add relevant labels (e.g., "feature", "enhancement")

    2. **Tasks**: Specific, actionable units of work
       - Set issue_type to "task" (default)
       - Set appropriate priority based on urgency
       - Break down into small, focused work (ideally 30-120 minutes)
       - Add parent_id to link tasks to their epic
       - Provide acceptance criteria for verification

    3. **Bugs**: Defects or issues that need fixing
       - Set issue_type to "bug"
       - Use higher priority based on severity
       - Include reproduction steps if applicable
       - Add labels like "critical", "regression", etc.

    4. **Chores**: Maintenance tasks or cleanup work
       - Set issue_type to "chore"
       - Typically lower priority (P2-P4)
       - Add labels like "maintenance", "refactor", "cleanup"

    ## Guidelines for Task Creation

    - Keep tasks small and focused (ideally 30-120 minutes)
    - Add descriptive titles that indicate what will be done
    - Provide clear descriptions with context and rationale
    - Include acceptance criteria for verification
    - Use parent_id to organize tasks under their epic
    - Set appropriate priority based on urgency and dependencies
    - Add labels for categorization and filtering
    - Set assignee when appropriate

    ## Priority Guidelines

    - P0 (Critical): Blocking progress, urgent customer issues
    - P1 (High): Important but not blocking, should be done soon
    - P2 (Medium): Standard priority, default for most work
    - P3 (Low): Nice to have, can be deferred
    - P4 (Lowest): Backlog items, uncertain value

    ## Labeling Strategy

    Use labels to categorize and filter work:
    - By area: "frontend", "backend", "database", "api"
    - By type: "feature", "bug", "refactor", "test"
    - By status: "needs-review", "ready", "blocked"
    - By urgency: "urgent", "asap", "eventually"

    If no new issues are needed, simply confirm that the graph is complete.
    """
  end

  defp build_create_task_function(created_tasks) do
    Function.new!(%{
      name: "create_task",
      description: "Create a new issue in the task graph",
      parameters_schema: %{
        type: "object",
        properties: %{
          title: %{
            type: "string",
            description: "The title of the issue"
          },
          description: %{
            type: "string",
            description: "A detailed description of what needs to be done"
          },
          parent_id: %{
            type: ["string", "null"],
            description: "Optional parent issue ID for hierarchical organization"
          },
          issue_type: %{
            type: "string",
            description: "Issue type: epic, task, feature, bug, or chore",
            enum: ["epic", "task", "feature", "bug", "chore"],
            default: "task"
          },
          priority: %{
            type: "string",
            description:
              "Priority level: P0 (critical), P1 (high), P2 (medium), P3 (low), P4 (lowest)",
            enum: ["P0", "P1", "P2", "P3", "P4"],
            default: "P2"
          },
          labels: %{
            type: "array",
            items: %{type: "string"},
            description: "List of labels to categorize the issue"
          },
          assignee: %{
            type: ["string", "null"],
            description: "The assignee for the issue"
          },
          design: %{
            type: ["string", "null"],
            description: "Design notes and technical approach"
          },
          acceptance: %{
            type: ["string", "null"],
            description: "Acceptance criteria for the issue"
          },
          notes: %{
            type: ["string", "null"],
            description: "Additional notes or context"
          },
          estimate: %{
            type: ["integer", "null"],
            description: "Time estimate in minutes"
          }
        },
        required: ["title", "description"]
      },
      function: fn args, _context ->
        title = args["title"]
        description = args["description"]
        parent_id = args["parent_id"]
        issue_type = args["issue_type"]

        labels = args["labels"] || []

        # Add yoke-planned label to epics so they don't get re-planned immediately
        labels =
          if issue_type == "epic" do
            ["yoke-planned" | labels]
          else
            labels
          end

        opts = [
          issue_type: issue_type,
          priority: args["priority"],
          labels: labels,
          assignee: args["assignee"],
          design: args["design"],
          acceptance: args["acceptance"],
          notes: args["notes"],
          estimate: args["estimate"]
        ]

        # Remove nil values from opts
        opts = Enum.reject(opts, fn {_k, v} -> is_nil(v) end)

        case Yoke.Tasks.create(title, description, parent_id, opts) do
          {:ok, task} ->
            Agent.update(created_tasks, fn tasks -> [task | tasks] end)
            {:ok, "Task created: #{task["id"] || task["title"]}"}

          {:error, reason} ->
            {:error, "Failed to create task: #{inspect(reason)}"}
        end
      end
    })
  end

  defp run_llm_chain(system_prompt, create_task_fn, epic_id \\ nil) do
    verbose = Application.get_env(:yoke, :planner_verbose, false)

    # Get active provider configuration
    active_provider = Application.get_env(:yoke, :active_llm_provider, :openai)
    provider_config = Yoke.LLMProviders.get(active_provider)

    # Build LLM options from provider config
    llm_opts = build_llm_opts(provider_config, verbose)

    # Extract module and create LLM
    # Note: new! returns the struct directly (not a tuple), or raises on error
    llm = provider_config.module.new!(llm_opts)

    # Build and run the chain
    system_message = Message.new_system!(system_prompt)

    log(verbose, "Sending to LLM for epic #{epic_id}:")
    log(verbose, "  Endpoint: #{provider_config.endpoint || "default"}")
    log(verbose, "  Model: #{provider_config.model || "default"}")
    log(verbose, "  System prompt length: #{String.length(system_prompt)} chars")
    log(verbose, "  Tool: #{create_task_fn.name}")
    log(verbose, "  Timeout: #{llm_opts[:receive_timeout] || 60000}ms")

    chain_result =
      LLMChain.new!(%{
        llm: llm,
        verbose: verbose
      })
      |> LLMChain.add_message(system_message)
      |> LLMChain.add_message(Message.new_user!("Create tasks to complete this epic"))
      |> LLMChain.add_tools(create_task_fn)
      |> LLMChain.run(mode: :while_needs_response)

    case chain_result do
      {:ok, chain} ->
        # Find the last assistant message (LLM response)
        assistant_messages =
          Enum.filter(chain.messages, fn msg -> msg.role == :assistant end)

        last_response = List.first(assistant_messages)
        response_received = last_response != nil

        if last_response do
          log(verbose, "✅ LLM responded for epic #{epic_id}")
          log(verbose, "  Content: #{inspect(last_response.content)}")
          log(verbose, "  Tool calls: #{inspect(last_response.tool_calls)}")
        else
          log(verbose, "⚠️  No assistant response received from LLM for epic #{epic_id}")
          log(verbose, "  Chain messages count: #{length(chain.messages)}")
        end

        {:ok, chain, response_received}

      {:error, _chain, error} ->
        log(true, "❌ LLM chain error for epic #{epic_id}: #{inspect(error)}")
        {:error, "LLM chain failed: #{inspect(error)}"}
    end
  rescue
    e ->
      log(true, "❌ LLM chain exception for epic #{epic_id}: #{inspect(e)}")
      {:error, "LLM chain failed: #{inspect(e)}"}
  end

  defp build_llm_opts(provider_config, verbose \\ false) do
    # Build options map from provider config
    # Start with extended timeout (300 seconds = 5 minutes for complex planning)
    opts = %{receive_timeout: 300_000}

    # Enable verbose API logging when planner_verbose is enabled
    opts =
      if verbose do
        Map.put(opts, :verbose_api, true)
      else
        opts
      end

    # Add endpoint if specified
    opts =
      if provider_config.endpoint do
        Map.put(opts, :endpoint, provider_config.endpoint)
      else
        opts
      end

    # Add model if specified
    opts =
      if provider_config.model do
        Map.put(opts, :model, provider_config.model)
      else
        opts
      end

    # Add temperature if specified
    opts =
      if provider_config.temperature do
        Map.put(opts, :temperature, provider_config.temperature)
      else
        opts
      end

    # Add API key if specified (per-provider key takes precedence)
    opts =
      if provider_config.api_key do
        Map.put(opts, :api_key, provider_config.api_key)
      else
        opts
      end

    opts
  end
end
