defmodule Yoke.Tasks do
  @moduledoc """
  Task tracker API replacing the Beads CLI wrapper.

  Provides functions to create, update, and query tasks stored in SQLite.
  This is a pure Elixir implementation with no external CLI dependencies.

  ## Configuration

  Database path is configured via Application config:

      config :yoke, :db_path, System.get_env("YOKE_DB_PATH") || ".yoke/tasks.db"

  For tests, use in-memory database:

      config :yoke, :db_path, ":memory:"
  """

  alias Yoke.Tasks.{Repo, Issue}

  @doc """
  Returns a list of ready (unblocked) tasks.

  Tasks are ready when:
  - Status is "open"
  - No blocking dependencies exist (dependencies with type='blocks' where blocker is not closed)

  ## Examples

      iex> Yoke.Tasks.ready()
      {:ok, [%{"id" => "task-123", "title" => "Example", ...}]}

  """
  @spec ready() :: {:ok, list(map())} | {:error, term()}
  def ready do
    case Repo.list_ready() do
      {:ok, issues} -> {:ok, Enum.map(issues, &issue_to_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Exports all issues in the task graph.

  Returns a list of all issues with their full details.

  ## Examples

      iex> Yoke.Tasks.export()
      {:ok, [%{"id" => "task-123", ...}, ...]}

  """
  @spec export() :: {:ok, list(map())} | {:error, term()}
  def export do
    case Repo.list_issues() do
      {:ok, issues} -> {:ok, Enum.map(issues, &issue_to_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Creates a new task with optional metadata.

  ## Parameters

  - `title` - Task title (required)
  - `description` - Task description (required)
  - `parent_id` - Optional parent task ID
  - `opts` - Keyword list of optional metadata:
    - `:issue_type` - Issue type ("epic", "task", "feature", "bug", "chore"), default: "task"
    - `:priority` - Priority level ("P0"-"P4"), default: "P2"
    - `:labels` - List of label strings
    - `:assignee` - Assignee name/email
    - `:design` - Design notes
    - `:acceptance` - Acceptance criteria
    - `:notes` - Additional notes
    - `:estimate` - Time estimate in minutes

  ## Examples

      iex> Yoke.Tasks.create("Task Title", "Task description")
      {:ok, %{"id" => "task-01AN4Z...", "title" => "Task Title", ...}}

      iex> Yoke.Tasks.create("Child Task", "Description", "parent-123")
      {:ok, %{"id" => "task-...", "parent_id" => "parent-123", ...}}

      iex> Yoke.Tasks.create("Epic", "Description", nil, issue_type: "epic", priority: "P1")
      {:ok, %{"id" => "epic-...", "issue_type" => "epic", ...}}

  """
  @spec create(String.t(), String.t(), String.t() | nil, keyword()) ::
          {:ok, map()} | {:error, term()}
  def create(title, description, parent_id \\ nil, opts \\ []) do
    attrs = %{
      title: title,
      description: description,
      parent_id: parent_id,
      issue_type: opts[:issue_type],
      priority: opts[:priority],
      assignee: opts[:assignee],
      design: opts[:design],
      acceptance: opts[:acceptance],
      notes: opts[:notes],
      estimate: opts[:estimate]
    }

    # Remove nil values
    attrs = Enum.reject(attrs, fn {_k, v} -> is_nil(v) end) |> Map.new()

    # Create the issue with labels if provided
    create_opts = if opts[:labels], do: [labels: opts[:labels]], else: []

    case Repo.create_issue(attrs, create_opts) do
      {:ok, issue} -> {:ok, issue_to_map(issue)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Returns details for a specific task.

  Includes labels, dependencies, comments, and events.

  ## Examples

      iex> Yoke.Tasks.details("task-123")
      {:ok, %{"id" => "task-123", "labels" => ["bug"], ...}}

      iex> Yoke.Tasks.details("nonexistent")
      {:error, :not_found}

  """
  @spec details(String.t()) :: {:ok, map()} | {:error, :not_found | term()}
  def details(id) do
    case Repo.get_issue(id) do
      {:ok, issue} -> {:ok, issue_to_map(issue)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Updates the status of an issue.

  Also logs an event for the status change.

  ## Examples

      iex> Yoke.Tasks.update_status("task-123", "in_progress")
      {:ok, %{"id" => "task-123", "status" => "in_progress", ...}}

      iex> Yoke.Tasks.update_status("nonexistent", "closed")
      {:error, :not_found}

  """
  @spec update_status(String.t(), String.t()) :: {:ok, map()} | {:error, :not_found | term()}
  def update_status(id, status) when is_binary(status) do
    case Repo.update_status(id, status) do
      {:ok, issue} -> {:ok, issue_to_map(issue)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Adds labels to an existing issue.

  ## Examples

      iex> Yoke.Tasks.add_labels("task-123", ["yoke-planned"])
      {:ok, 1}

      iex> Yoke.Tasks.add_labels("task-123", ["bug", "urgent"])
      {:ok, 2}

  """
  @spec add_labels(String.t(), list(String.t())) :: {:ok, integer()} | {:error, term()}
  def add_labels(id, labels) when is_list(labels) do
    Repo.add_labels(id, labels)
  end

  @doc """
  Closes a task.

  ## Examples

      iex> Yoke.Tasks.close("task-123")
      {:ok, %{"id" => "task-123", "status" => "closed", ...}}

      iex> Yoke.Tasks.close("nonexistent")
      {:error, :not_found}

  """
  @spec close(String.t()) :: {:ok, map()} | {:error, :not_found | term()}
  def close(id) do
    case Repo.close_issue(id) do
      {:ok, issue} -> {:ok, issue_to_map(issue)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Adds a comment to an issue.

  ## Examples

      iex> Yoke.Tasks.add_comment("task-123", "Working on this", "dev")
      {:ok, %{"id" => 1, "text" => "Working on this", ...}}

  """
  @spec add_comment(String.t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def add_comment(issue_id, text, author \\ "") do
    case Repo.create_comment(issue_id, text, author) do
      {:ok, comment} ->
        {:ok,
         %{
           "id" => comment.id,
           "issue_id" => comment.issue_id,
           "text" => comment.text,
           "author" => comment.author,
           "created_at" => comment.created_at
         }}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Creates a dependency between two issues.

  ## Examples

      iex> Yoke.Tasks.add_dependency("task-2", "task-1", "blocks")
      {:ok, %{"issue_id" => "task-2", "depends_on_id" => "task-1", ...}}

  """
  @spec add_dependency(String.t(), String.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def add_dependency(issue_id, depends_on_id, type \\ "blocks") do
    case Repo.create_dependency(issue_id, depends_on_id, type) do
      {:ok, dep} ->
        {:ok,
         %{
           "issue_id" => dep.issue_id,
           "depends_on_id" => dep.depends_on_id,
           "type" => dep.type
         }}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Gets child issues (issues where parent_id = id).

  ## Examples

      iex> Yoke.Tasks.children("epic-123")
      {:ok, [%{"id" => "task-1", ...}, ...]}

  """
  @spec children(String.t()) :: {:ok, list(map())} | {:error, term()}
  def children(parent_id) do
    case Repo.get_children(parent_id) do
      {:ok, issues} -> {:ok, Enum.map(issues, &issue_to_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  # Private Functions

  @doc """
  Formats an issue for use in AI prompts.

  Returns a structured, readable string representation of the task
  suitable for injection into OpenCode prompts.

  ## Examples

      iex> Yoke.Tasks.format_for_prompt("task-123")
      \"\"\"
      Task ID: task-123
      Type: task
      Priority: P2
      Title: Implement feature X
      Description: Add new feature X to the system
      Acceptance Criteria: Feature X works correctly
      Notes: None
      \"\"\"

  """
  @spec format_for_prompt(String.t() | map()) :: String.t()
  def format_for_prompt(issue_id) when is_binary(issue_id) do
    case details(issue_id) do
      {:ok, issue} -> format_issue_for_prompt(issue)
      {:error, _} -> "Task ID: #{issue_id}\nStatus: not found"
    end
  end

  def format_for_prompt(issue_map) when is_map(issue_map) do
    format_issue_for_prompt(issue_map)
  end

  defp format_issue_for_prompt(issue) do
    acceptance = issue["acceptance"]
    notes = issue["notes"]
    design = issue["design"]
    type = issue["issue_type"] || "task"

    """
    Task ID: #{issue["id"]}
    Type: #{type}
    Priority: #{issue["priority"]}
    Title: #{issue["title"]}
    Description: #{issue["description"]}
    Acceptance Criteria: #{if acceptance && acceptance != "", do: acceptance, else: "None"}
    Notes: #{if notes && notes != "", do: notes, else: "None"}
    Design: #{if design && design != "", do: design, else: "None"}
    """
    |> String.trim()
  end

  defp issue_to_map(%Issue{} = issue) do
    base = %{
      "id" => issue.id,
      "title" => issue.title,
      "description" => issue.description,
      "design" => issue.design,
      "acceptance" => issue.acceptance,
      "notes" => issue.notes,
      "status" => issue.status,
      "priority" => issue.priority,
      "issue_type" => issue.issue_type,
      "assignee" => issue.assignee,
      "estimate" => issue.estimate,
      "parent_id" => issue.parent_id,
      "created_at" => issue.created_at,
      "updated_at" => issue.updated_at,
      "closed_at" => issue.closed_at
    }

    base = if issue.labels, do: Map.put(base, "labels", issue.labels), else: base

    base =
      if issue.dependencies, do: Map.put(base, "dependencies", issue.dependencies), else: base

    base = if issue.comments, do: Map.put(base, "comments", issue.comments), else: base
    base = if issue.events, do: Map.put(base, "events", issue.events), else: base

    base
  end
end
