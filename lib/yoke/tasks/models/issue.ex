defmodule Yoke.Tasks.Issue do
  @moduledoc """
  Issue model representing a task, epic, bug, chore, or feature.

  ## Fields

  - `id` - ULID identifier (e.g., "task-01AN4Z07BY79KA1307SR9X4MV3")
  - `title` - Issue title (required, max 500 chars)
  - `description` - Detailed description
  - `design` - Technical design notes
  - `acceptance` - Acceptance criteria
  - `notes` - Additional context
  - `status` - "open", "in_progress", "closed", or "blocked"
  - `priority` - "P0" (critical) through "P4" (lowest)
  - `issue_type` - "epic", "task", "feature", "bug", or "chore"
  - `assignee` - Assigned person
  - `estimate` - Time estimate in minutes
  - `parent_id` - Parent issue ID for hierarchical organization
  - `created_at` - Creation timestamp
  - `updated_at` - Last update timestamp
  - `closed_at` - Close timestamp (nil if not closed)
  """

  @type t :: %__MODULE__{
          id: String.t() | nil,
          title: String.t(),
          description: String.t(),
          design: String.t(),
          acceptance: String.t(),
          notes: String.t(),
          status: String.t(),
          priority: String.t(),
          issue_type: String.t(),
          assignee: String.t() | nil,
          estimate: integer() | nil,
          parent_id: String.t() | nil,
          labels: list(String.t()),
          dependencies: list(any()),
          comments: list(any()),
          events: list(any()),
          created_at: String.t() | nil,
          updated_at: String.t() | nil,
          closed_at: String.t() | nil
        }

  defstruct [
    :id,
    :title,
    :description,
    :design,
    :acceptance,
    :notes,
    :status,
    :priority,
    :issue_type,
    :assignee,
    :estimate,
    :parent_id,
    :created_at,
    :updated_at,
    :closed_at,
    labels: [],
    dependencies: [],
    comments: [],
    events: []
  ]

  @valid_priorities ["P0", "P1", "P2", "P3", "P4"]
  @valid_types ["epic", "task", "feature", "bug", "chore"]
  @valid_statuses ["open", "in_progress", "closed", "blocked"]

  @doc """
  Creates a new Issue struct from a database row map.

  ## Examples

      iex> row = %{"id" => "task-123", "title" => "Example", "status" => "open"}
      iex> Yoke.Tasks.Issue.from_map(row)
      %Yoke.Tasks.Issue{id: "task-123", title: "Example", status: "open"}

  """
  @spec from_map(map()) :: t()
  def from_map(map) when is_map(map) do
    %__MODULE__{
      id: map["id"] || map[:id],
      title: map["title"] || map[:title] || "",
      description: map["description"] || map[:description] || "",
      design: map["design"] || map[:design] || "",
      acceptance: map["acceptance"] || map[:acceptance] || "",
      notes: map["notes"] || map[:notes] || "",
      status: map["status"] || map[:status] || "open",
      priority: map["priority"] || map[:priority] || "P2",
      issue_type: map["issue_type"] || map[:issue_type] || "task",
      assignee: map["assignee"] || map[:assignee],
      estimate: map["estimate"] || map[:estimate],
      parent_id: map["parent_id"] || map[:parent_id],
      created_at: map["created_at"] || map[:created_at],
      updated_at: map["updated_at"] || map[:updated_at],
      closed_at: map["closed_at"] || map[:closed_at]
    }
  end

  @doc """
  Validates an issue struct.

  Returns `:ok` if valid, or `{:error, reason}` if invalid.

  ## Examples

      iex> issue = %Yoke.Tasks.Issue{title: "Valid", status: "open", priority: "P2"}
      iex> Yoke.Tasks.Issue.validate(issue)
      :ok

      iex> issue = %Yoke.Tasks.Issue{title: "", status: "open", priority: "P2"}
      iex> Yoke.Tasks.Issue.validate(issue)
      {:error, "title is required"}

  """
  @spec validate(t()) :: :ok | {:error, String.t()}
  def validate(%__MODULE__{} = issue) do
    cond do
      is_nil(issue.title) or issue.title == "" ->
        {:error, "title is required"}

      String.length(issue.title) > 500 ->
        {:error, "title exceeds 500 characters"}

      issue.status not in @valid_statuses ->
        {:error, "invalid status: #{issue.status}"}

      issue.priority not in @valid_priorities ->
        {:error, "invalid priority: #{issue.priority}"}

      issue.issue_type not in @valid_types ->
        {:error, "invalid issue_type: #{issue.issue_type}"}

      true ->
        :ok
    end
  end

  @doc """
  Returns a map suitable for database insertion.

  ## Examples

      iex> issue = %Yoke.Tasks.Issue{id: "task-123", title: "Example"}
      iex> Yoke.Tasks.Issue.to_db_map(issue)
      %{id: "task-123", title: "Example", description: "", ...}

  """
  @spec to_db_map(t()) :: map()
  def to_db_map(%__MODULE__{} = issue) do
    %{
      id: issue.id,
      title: issue.title,
      description: issue.description,
      design: issue.design,
      acceptance: issue.acceptance,
      notes: issue.notes,
      status: issue.status,
      priority: issue.priority,
      issue_type: issue.issue_type,
      assignee: issue.assignee,
      estimate: issue.estimate,
      parent_id: issue.parent_id,
      created_at: issue.created_at,
      updated_at: issue.updated_at,
      closed_at: issue.closed_at
    }
  end

  @doc """
  Returns true if the issue is closed.

  ## Examples

      iex> issue = %Yoke.Tasks.Issue{status: "closed"}
      iex> Yoke.Tasks.Issue.closed?(issue)
      true

      iex> issue = %Yoke.Tasks.Issue{status: "open"}
      iex> Yoke.Tasks.Issue.closed?(issue)
      false

  """
  @spec closed?(t()) :: boolean()
  def closed?(%__MODULE__{status: "closed"}), do: true
  def closed?(%__MODULE__{}), do: false

  @doc """
  Returns true if the issue is ready (open and not blocked).

  ## Examples

      iex> issue = %Yoke.Tasks.Issue{status: "open"}
      iex> Yoke.Tasks.Issue.ready?(issue)
      true

      iex> issue = %Yoke.Tasks.Issue{status: "blocked"}
      iex> Yoke.Tasks.Issue.ready?(issue)
      false

  """
  @spec ready?(t()) :: boolean()
  def ready?(%__MODULE__{status: "open"}), do: true
  def ready?(%__MODULE__{}), do: false
end
