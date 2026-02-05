defmodule Yoke.Tasks.Label do
  @moduledoc """
  Label model representing categorization tags for issues.

  ## Fields

  - `issue_id` - The issue this label belongs to
  - `label` - The label text
  """

  @type t :: %__MODULE__{
          issue_id: String.t(),
          label: String.t()
        }

  defstruct [:issue_id, :label]

  @doc """
  Creates a new Label struct from a database row map.

  ## Examples

      iex> row = %{"issue_id" => "task-1", "label" => "bug"}
      iex> Yoke.Tasks.Label.from_map(row)
      %Yoke.Tasks.Label{issue_id: "task-1", label: "bug"}

  """
  @spec from_map(map()) :: t()
  def from_map(map) when is_map(map) do
    %__MODULE__{
      issue_id: map["issue_id"] || map[:issue_id],
      label: map["label"] || map[:label]
    }
  end

  @doc """
  Validates a label struct.

  ## Examples

      iex> label = %Yoke.Tasks.Label{issue_id: "task-1", label: "urgent"}
      iex> Yoke.Tasks.Label.validate(label)
      :ok

      iex> label = %Yoke.Tasks.Label{issue_id: "task-1", label: ""}
      iex> Yoke.Tasks.Label.validate(label)
      {:error, "label cannot be empty"}

  """
  @spec validate(t()) :: :ok | {:error, String.t()}
  def validate(%__MODULE__{} = label) do
    cond do
      is_nil(label.issue_id) or label.issue_id == "" ->
        {:error, "issue_id is required"}

      is_nil(label.label) or label.label == "" ->
        {:error, "label cannot be empty"}

      true ->
        :ok
    end
  end

  @doc """
  Returns a map suitable for database insertion.

  ## Examples

      iex> label = %Yoke.Tasks.Label{issue_id: "task-1", label: "feature"}
      iex> Yoke.Tasks.Label.to_db_map(label)
      %{issue_id: "task-1", label: "feature"}

  """
  @spec to_db_map(t()) :: map()
  def to_db_map(%__MODULE__{} = label) do
    %{
      issue_id: label.issue_id,
      label: label.label
    }
  end
end
