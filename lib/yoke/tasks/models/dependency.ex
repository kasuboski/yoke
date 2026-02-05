defmodule Yoke.Tasks.Dependency do
  @moduledoc """
  Dependency model representing relationships between issues.

  ## Fields

  - `issue_id` - The issue that depends on another
  - `depends_on_id` - The issue that blocks the first
  - `type` - "blocks" or "parent-child"
  - `created_at` - Creation timestamp
  """

  @type t :: %__MODULE__{
          issue_id: String.t(),
          depends_on_id: String.t(),
          type: String.t(),
          created_at: String.t() | nil
        }

  defstruct [:issue_id, :depends_on_id, :type, :created_at]

  @valid_types ["blocks", "parent-child"]

  @doc """
  Creates a new Dependency struct from a database row map.

  ## Examples

      iex> row = %{"issue_id" => "task-2", "depends_on_id" => "task-1", "type" => "blocks"}
      iex> Yoke.Tasks.Dependency.from_map(row)
      %Yoke.Tasks.Dependency{issue_id: "task-2", depends_on_id: "task-1", type: "blocks"}

  """
  @spec from_map(map()) :: t()
  def from_map(map) when is_map(map) do
    %__MODULE__{
      issue_id: map["issue_id"] || map[:issue_id],
      depends_on_id: map["depends_on_id"] || map[:depends_on_id],
      type: map["type"] || map[:type] || "blocks",
      created_at: map["created_at"] || map[:created_at]
    }
  end

  @doc """
  Validates a dependency struct.

  ## Examples

      iex> dep = %Yoke.Tasks.Dependency{issue_id: "task-1", depends_on_id: "task-2", type: "blocks"}
      iex> Yoke.Tasks.Dependency.validate(dep)
      :ok

      iex> dep = %Yoke.Tasks.Dependency{issue_id: "task-1", depends_on_id: "task-1", type: "blocks"}
      iex> Yoke.Tasks.Dependency.validate(dep)
      {:error, "issue cannot depend on itself"}

  """
  @spec validate(t()) :: :ok | {:error, String.t()}
  def validate(%__MODULE__{} = dep) do
    cond do
      is_nil(dep.issue_id) or dep.issue_id == "" ->
        {:error, "issue_id is required"}

      is_nil(dep.depends_on_id) or dep.depends_on_id == "" ->
        {:error, "depends_on_id is required"}

      dep.issue_id == dep.depends_on_id ->
        {:error, "issue cannot depend on itself"}

      dep.type not in @valid_types ->
        {:error, "invalid dependency type: #{dep.type}"}

      true ->
        :ok
    end
  end

  @doc """
  Returns a map suitable for database insertion.

  ## Examples

      iex> dep = %Yoke.Tasks.Dependency{issue_id: "task-1", depends_on_id: "task-2"}
      iex> Yoke.Tasks.Dependency.to_db_map(dep)
      %{issue_id: "task-1", depends_on_id: "task-2", type: "blocks"}

  """
  @spec to_db_map(t()) :: map()
  def to_db_map(%__MODULE__{} = dep) do
    %{
      issue_id: dep.issue_id,
      depends_on_id: dep.depends_on_id,
      type: dep.type || "blocks"
    }
  end
end
