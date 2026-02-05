defmodule Yoke.Tasks.Event do
  @moduledoc """
  Event model representing audit log entries for issue changes.

  ## Fields

  - `id` - Auto-incremented integer ID
  - `issue_id` - The issue this event belongs to
  - `event_type` - Type of event (e.g., "status_change", "label_added")
  - `actor` - Who made the change
  - `old_value` - Previous value (optional)
  - `new_value` - New value (optional)
  - `comment` - Additional context (optional)
  - `created_at` - Creation timestamp
  """

  @type t :: %__MODULE__{
          id: integer() | nil,
          issue_id: String.t(),
          event_type: String.t(),
          actor: String.t(),
          old_value: String.t() | nil,
          new_value: String.t() | nil,
          comment: String.t() | nil,
          created_at: String.t() | nil
        }

  defstruct [:id, :issue_id, :event_type, :actor, :old_value, :new_value, :comment, :created_at]

  @doc """
  Creates a new Event struct from a database row map.

  ## Examples

      iex> row = %{"id" => 1, "issue_id" => "task-1", "event_type" => "status_change", "new_value" => "closed"}
      iex> Yoke.Tasks.Event.from_map(row)
      %Yoke.Tasks.Event{id: 1, issue_id: "task-1", event_type: "status_change", new_value: "closed"}

  """
  @spec from_map(map()) :: t()
  def from_map(map) when is_map(map) do
    %__MODULE__{
      id: map["id"] || map[:id],
      issue_id: map["issue_id"] || map[:issue_id],
      event_type: map["event_type"] || map[:event_type],
      actor: map["actor"] || map[:actor] || "",
      old_value: map["old_value"] || map[:old_value],
      new_value: map["new_value"] || map[:new_value],
      comment: map["comment"] || map[:comment],
      created_at: map["created_at"] || map[:created_at]
    }
  end

  @doc """
  Validates an event struct.

  ## Examples

      iex> event = %Yoke.Tasks.Event{issue_id: "task-1", event_type: "created"}
      iex> Yoke.Tasks.Event.validate(event)
      :ok

      iex> event = %Yoke.Tasks.Event{issue_id: "task-1", event_type: ""}
      iex> Yoke.Tasks.Event.validate(event)
      {:error, "event_type cannot be empty"}

  """
  @spec validate(t()) :: :ok | {:error, String.t()}
  def validate(%__MODULE__{} = event) do
    cond do
      is_nil(event.issue_id) or event.issue_id == "" ->
        {:error, "issue_id is required"}

      is_nil(event.event_type) or event.event_type == "" ->
        {:error, "event_type cannot be empty"}

      true ->
        :ok
    end
  end

  @doc """
  Returns a map suitable for database insertion.

  ## Examples

      iex> event = %Yoke.Tasks.Event{issue_id: "task-1", event_type: "status_change", old_value: "open", new_value: "closed"}
      iex> Yoke.Tasks.Event.to_db_map(event)
      %{issue_id: "task-1", event_type: "status_change", old_value: "open", new_value: "closed", ...}

  """
  @spec to_db_map(t()) :: map()
  def to_db_map(%__MODULE__{} = event) do
    %{
      issue_id: event.issue_id,
      event_type: event.event_type,
      actor: event.actor || "",
      old_value: event.old_value,
      new_value: event.new_value,
      comment: event.comment
    }
  end

  @doc """
  Creates an event for a status change.

  ## Examples

      iex> Yoke.Tasks.Event.status_change("task-1", "open", "closed", "yoke")
      %Yoke.Tasks.Event{issue_id: "task-1", event_type: "status_change", old_value: "open", new_value: "closed", actor: "yoke"}

  """
  @spec status_change(String.t(), String.t(), String.t(), String.t()) :: t()
  def status_change(issue_id, old_status, new_status, actor \\ "yoke") do
    %__MODULE__{
      issue_id: issue_id,
      event_type: "status_change",
      old_value: old_status,
      new_value: new_status,
      actor: actor
    }
  end

  @doc """
  Creates an event for label addition.

  ## Examples

      iex> Yoke.Tasks.Event.label_added("task-1", "urgent", "yoke")
      %Yoke.Tasks.Event{issue_id: "task-1", event_type: "label_added", new_value: "urgent", actor: "yoke"}

  """
  @spec label_added(String.t(), String.t(), String.t()) :: t()
  def label_added(issue_id, label, actor \\ "yoke") do
    %__MODULE__{
      issue_id: issue_id,
      event_type: "label_added",
      new_value: label,
      actor: actor
    }
  end

  @doc """
  Creates an event for issue creation.

  ## Examples

      iex> Yoke.Tasks.Event.created("task-1", "yoke")
      %Yoke.Tasks.Event{issue_id: "task-1", event_type: "created", actor: "yoke"}

  """
  @spec created(String.t(), String.t()) :: t()
  def created(issue_id, actor \\ "yoke") do
    %__MODULE__{
      issue_id: issue_id,
      event_type: "created",
      actor: actor
    }
  end
end
