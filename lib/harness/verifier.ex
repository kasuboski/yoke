defmodule Harness.Verifier do
  @moduledoc """
  Verifier component for validating completed work.

  Uses OpenCode to verify that tasks have been completed correctly.
  """

  @doc """
  Verifies that a task has been completed correctly.

  ## Parameters
    - task: A map containing task information with at least an "id" field

  ## Examples

      iex> Harness.TestSupport.CLIMock.expect("bunx", ["--bun", "opencode-ai", "run", "I just attempted to fix task 123.\nTask ID: 123\nType: task\nPriority: P2\nTitle: Test task\nDescription: Description\nAcceptance Criteria: None\nNotes: None\nDesign: None\n\nVerify the work.\n1. Check the git diff.\n2. Run relevant tests.\n3. If successful, output \"VERIFIED\".\n4. If failed, output \"FAILED: <reason>\".\n", "--format", "json"], {:ok, "VERIFIED", 0})
      iex> Harness.Verifier.verify(%{"id" => "123"})
      :ok

      iex> Harness.TestSupport.CLIMock.expect("bunx", ["--bun", "opencode-ai", "run", "I just attempted to fix task 123.\nTask ID: 123\nType: task\nPriority: P2\nTitle: Test task\nDescription: Description\nAcceptance Criteria: None\nNotes: None\nDesign: None\n\nVerify the work.\n1. Check the git diff.\n2. Run relevant tests.\n3. If successful, output \"VERIFIED\".\n4. If failed, output \"FAILED: <reason>\".\n", "--format", "json"], {:ok, "FAILED: Tests do not pass", 0})
      iex> Harness.Verifier.verify(%{"id" => "123"})
      {:error, "Verification failed: Tests do not pass"}

  """
  def verify(task) do
    task_id = Map.get(task, "id") || Map.get(task, :id)
    prompt = build_task_verification_prompt(task_id, task)

    case Harness.CLI.OpenCode.run(prompt) do
      {:ok, output} ->
        parse_verification_output(output)

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Verifies that an epic's acceptance criteria are met.

  All child tasks should already be closed (beads dependency tracking).
  This verifies the acceptance criteria defined in the epic.

  ## Examples

      iex> epic = %{"id" => "epic-1", "acceptance" => "API returns 200"}
      iex> Harness.TestSupport.CLIMock.expect("bunx", ["--bun", "opencode-ai", "run", "Verify epic epic-1 acceptance criteria...", "--format", "json"], {:ok, "VERIFIED", 0})
      iex> Harness.Verifier.verify_epic(epic)
      :ok

  """
  def verify_epic(epic) do
    prompt = build_epic_verification_prompt(epic)

    case Harness.CLI.OpenCode.run(prompt) do
      {:ok, output} ->
        parse_verification_output(output)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp build_task_verification_prompt(task_id, task) do
    task_details =
      case task do
        %{"issue_type" => _, "priority" => _, "title" => _, "description" => _} ->
          Yoke.Tasks.format_for_prompt(task)

        _ ->
          case Yoke.Tasks.details(task_id) do
            {:ok, issue} when is_map(issue) ->
              Yoke.Tasks.format_for_prompt(issue)

            _ ->
              "Task ID: #{task_id}\nStatus: unable to fetch details"
          end
      end

    "I just attempted to fix task #{task_id}.\n" <>
      "#{task_details}\n\n" <>
      "Verify the work.\n" <>
      "1. Check the git diff.\n" <>
      "2. Run relevant tests.\n" <>
      "3. If successful, output \"VERIFIED\".\n" <>
      "4. If failed, output \"FAILED: <reason>\".\n"
  end

  defp build_epic_verification_prompt(epic) do
    epic_id = epic["id"]
    title = epic["title"]
    description = epic["description"]
    acceptance = epic["acceptance"] || ""

    epic_details =
      case epic do
        %{"issue_type" => _, "priority" => _, "title" => _, "description" => _} ->
          Yoke.Tasks.format_for_prompt(epic)

        _ ->
          case Yoke.Tasks.format_for_prompt(epic_id) do
            "Task ID: " <> _ -> "Task ID: #{epic_id}\nStatus: not found"
            details -> details
          end
      end

    "Verify epic #{epic_id} is complete and acceptance criteria are met.\n\n" <>
      "Epic Details:\n" <>
      "- Title: #{title}\n" <>
      "- Description: #{description}\n" <>
      "- Acceptance Criteria: #{acceptance}\n\n" <>
      "#{epic_details}\n\n" <>
      "All child tasks should already be closed. Your job is to verify:\n" <>
      "1. Review the acceptance criteria defined in the epic\n" <>
      "2. Check that the implemented work satisfies all criteria\n" <>
      "3. If all acceptance criteria are met, output \"VERIFIED\"\n" <>
      "4. If any criteria are not met, output \"FAILED: <specific unmet criteria>\"\n\n" <>
      "Focus only on whether the acceptance criteria are satisfied, not on code quality or testing (those were handled by individual task verification).\n"
  end

  defp parse_verification_output(output) do
    cond do
      String.contains?(output, "VERIFIED") ->
        :ok

      String.starts_with?(output, "FAILED:") ->
        reason = String.replace_prefix(output, "FAILED:", "")
        reason = String.trim_leading(reason)
        {:error, "Verification failed: #{reason}"}

      true ->
        {:error, "Verification failed: #{output}"}
    end
  end
end
