defmodule Yoke.Tasks.Comment do
  @moduledoc """
  Comment model representing notes added to issues.

  ## Fields

  - `id` - Auto-incremented integer ID
  - `issue_id` - The issue this comment belongs to
  - `author` - Who wrote the comment
  - `text` - Comment content
  - `created_at` - Creation timestamp
  """

  @type t :: %__MODULE__{
          id: integer() | nil,
          issue_id: String.t(),
          author: String.t(),
          text: String.t(),
          created_at: String.t() | nil
        }

  defstruct [:id, :issue_id, :author, :text, :created_at]

  @doc """
  Creates a new Comment struct from a database row map.

  ## Examples

      iex> row = %{"id" => 1, "issue_id" => "task-1", "text" => "Working on this"}
      iex> Yoke.Tasks.Comment.from_map(row)
      %Yoke.Tasks.Comment{id: 1, issue_id: "task-1", text: "Working on this"}

  """
  @spec from_map(map()) :: t()
  def from_map(map) when is_map(map) do
    %__MODULE__{
      id: map["id"] || map[:id],
      issue_id: map["issue_id"] || map[:issue_id],
      author: map["author"] || map[:author] || "",
      text: map["text"] || map[:text] || "",
      created_at: map["created_at"] || map[:created_at]
    }
  end

  @doc """
  Validates a comment struct.

  ## Examples

      iex> comment = %Yoke.Tasks.Comment{issue_id: "task-1", text: "Update"}
      iex> Yoke.Tasks.Comment.validate(comment)
      :ok

      iex> comment = %Yoke.Tasks.Comment{issue_id: "task-1", text: ""}
      iex> Yoke.Tasks.Comment.validate(comment)
      {:error, "text cannot be empty"}

  """
  @spec validate(t()) :: :ok | {:error, String.t()}
  def validate(%__MODULE__{} = comment) do
    cond do
      is_nil(comment.issue_id) or comment.issue_id == "" ->
        {:error, "issue_id is required"}

      is_nil(comment.text) or comment.text == "" ->
        {:error, "text cannot be empty"}

      true ->
        :ok
    end
  end

  @doc """
  Returns a map suitable for database insertion.

  ## Examples

      iex> comment = %Yoke.Tasks.Comment{issue_id: "task-1", author: "dev", text: "Update"}
      iex> Yoke.Tasks.Comment.to_db_map(comment)
      %{issue_id: "task-1", author: "dev", text: "Update"}

  """
  @spec to_db_map(t()) :: map()
  def to_db_map(%__MODULE__{} = comment) do
    %{
      issue_id: comment.issue_id,
      author: comment.author || "",
      text: comment.text
    }
  end
end
