defmodule Harness.Worker do
  require Logger

  @moduledoc """
  Worker component for executing tasks using OpenCode.

  Takes a task and executes it via the OpenCode AI agent.
  """

  @doc """
  Executes a task using OpenCode.

  ## Parameters
    - task: A map containing task information with at least an "id" field

  ## Examples

      iex> task_details = %{"id" => "123", "title" => "Test task", "description" => "Description", "acceptance" => "", "notes" => "", "design" => "", "issue_type" => "task", "priority" => "P2"}
      iex> Harness.TestSupport.CLIMock.expect("bunx", ["--bun", "opencode-ai", "run", "You are a software engineer. Complete the following task:\nTask ID: 123\nType: task\nPriority: P2\nTitle: Test task\nDescription: Description\nAcceptance Criteria: None\nNotes: None\nDesign: None\n\nAnalyze the requirements, then write the code and tests.\nDo not ask for permission. Just do it.", "--format", "json"], {:ok, "{\"result\": \"success\"}", 0})
      iex> Harness.Worker.execute(%{"id" => "123"})
      {:ok, "{\"result\": \"success\"}"}

      iex> task_details = %{"id" => "456", "title" => "Another task", "description" => "Desc", "acceptance" => "", "notes" => "", "design" => "", "issue_type" => "task", "priority" => "P2"}
      iex> Harness.TestSupport.CLIMock.expect("bunx", ["--bun", "opencode-ai", "run", "You are a software engineer. Complete the following task:\nTask ID: 456\nType: task\nPriority: P2\nTitle: Another task\nDescription: Desc\nAcceptance Criteria: None\nNotes: None\nDesign: None\n\nAnalyze the requirements, then write the code and tests.\nDo not ask for permission. Just do it.", "--format", "json"], {:ok, "{\"result\": \"done\"}", 0})
      iex> Harness.Worker.execute(%{"id" => "456"})
      {:ok, "{\"result\": \"done\"}"}

  """
  def execute(task) do
    task_id = Map.get(task, "id") || Map.get(task, :id)
    Logger.info("Worker: starting task #{task_id}")

    task_details =
      case task do
        %{"title" => _, "description" => _} ->
          Logger.debug("Worker: formatting task details from map")
          Yoke.Tasks.format_for_prompt(task)

        _ ->
          Logger.debug("Worker: formatting task details from task_id: #{task_id}")
          Yoke.Tasks.format_for_prompt(task_id)
      end

    Logger.debug("Worker: task_details prepared, length: #{byte_size(task_details)}")

    prompt =
      "You are a software engineer. Complete the following task:\n" <>
        "#{task_details}\n\n" <>
        "Analyze the requirements, then write the code and tests.\n" <>
        "Do not ask for permission. Just do it.\n"

    Logger.info("Worker: calling OpenCode for task #{task_id}")
    Harness.CLI.OpenCode.run(prompt)
  end
end
