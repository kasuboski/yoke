defmodule Harness.LoopTest do
  @moduledoc """
  Tests for the Loop GenServer.

  Uses LLMMock for LangChain interactions and real database for task operations.
  """

  use ExUnit.Case, async: false

  alias Yoke.Tasks.Database

  setup do
    Database.reset!()
    Harness.TestSupport.LLMMock.reset()
    Harness.TestSupport.CLIMock.reset()
    :ok
  end

  describe "GenServer lifecycle" do
    test "starts successfully" do
      assert Process.whereis(Harness.Loop) != nil
    end
  end

  describe "run_cycle/0" do
    test "triggers planner when no tasks are ready" do
      # No tasks in database, so planner should run
      Harness.TestSupport.LLMMock.expect(
        "Analyze the task graph",
        {:ok, "No new tasks needed"}
      )

      Harness.Loop.run_cycle()
      # If we get here without error, test passes
    end

    test "executes task when tasks are ready" do
      # Create a task
      {:ok, task} = Yoke.Tasks.create("Test Task", "A test task")

      # Mock Worker OpenCode CLI call
      Harness.TestSupport.CLIMock.expect(
        "bunx",
        [
          "opencode-ai",
          "run",
          "--format",
          "json",
          "--model",
          "zai-coding-plan/glm-4.7"
        ],
        {:ok, "Task completed output", 0}
      )

      # Mock Verifier OpenCode CLI call
      Harness.TestSupport.CLIMock.expect(
        "bunx",
        [
          "opencode-ai",
          "run",
          "--format",
          "json",
          "--model",
          "zai-coding-plan/glm-4.7"
        ],
        {:ok, "VERIFIED", 0}
      )

      Harness.Loop.run_cycle()

      # Task should have been closed
      {:ok, closed_task} = Yoke.Tasks.details(task["id"])
      assert closed_task["status"] == "closed"
    end

    test "plans epic when unplanned epic is ready" do
      # Create an unplanned epic
      {:ok, epic} =
        Yoke.Tasks.create("Build Feature", "Feature description", nil, issue_type: "epic")

      Harness.TestSupport.LLMMock.expect_with_tool(
        "Plan tasks for epic",
        fn tools ->
          create_task_tool = Enum.find(tools, fn tool -> tool.name == "create_task" end)

          create_task_tool.function.(
            %{
              "title" => "Setup project",
              "description" => "Initial setup"
            },
            nil
          )

          {:ok, "Epic planned"}
        end
      )

      Harness.Loop.run_cycle()

      # Verify epic was planned
      assert {:ok, updated_epic} = Yoke.Tasks.details(epic["id"])
      assert updated_epic["status"] == "in_progress"
      assert "yoke-planned" in updated_epic["labels"]
    end

    test "verifies and closes planned epic when all children done" do
      # Create a planned epic with completed children
      {:ok, epic} =
        Yoke.Tasks.create("Complete Feature", "Feature description", nil,
          issue_type: "epic",
          labels: ["yoke-planned"],
          acceptance: "Feature works"
        )

      # Create and complete child tasks
      {:ok, child1} = Yoke.Tasks.create("Child 1", "First task", epic["id"])
      {:ok, child2} = Yoke.Tasks.create("Child 2", "Second task", epic["id"])

      # Close the children
      Yoke.Tasks.close(child1["id"])
      Yoke.Tasks.close(child2["id"])

      # Mock epic verification to succeed via CLI
      Harness.TestSupport.CLIMock.expect(
        "bunx",
        [
          "opencode-ai",
          "run",
          "--format",
          "json",
          "--model",
          "zai-coding-plan/glm-4.7"
        ],
        {:ok, "VERIFIED", 0}
      )

      Harness.Loop.run_cycle()

      # Verify epic was closed
      assert {:ok, closed_epic} = Yoke.Tasks.details(epic["id"])
      assert closed_epic["status"] == "closed"
    end

    test "executes child task when epic has incomplete children" do
      # Create a planned epic with incomplete children
      {:ok, epic} =
        Yoke.Tasks.create("In Progress Epic", "Description", nil,
          issue_type: "epic",
          labels: ["yoke-planned"]
        )

      # Update epic to in_progress (simulating it was already planned)
      Yoke.Tasks.update_status(epic["id"], "in_progress")

      # Create a child but don't close it
      {:ok, child} = Yoke.Tasks.create("Child Task", "Incomplete", epic["id"])

      # Mock Worker for child task (code calls worker first)
      Harness.TestSupport.CLIMock.expect(
        "bunx",
        [
          "opencode-ai",
          "run",
          "--format",
          "json",
          "--model",
          "zai-coding-plan/glm-4.7"
        ],
        {:ok, "Child task completed", 0}
      )

      # Mock Verifier for child task (code calls verifier after worker)
      Harness.TestSupport.CLIMock.expect(
        "bunx",
        [
          "opencode-ai",
          "run",
          "--format",
          "json",
          "--model",
          "zai-coding-plan/glm-4.7"
        ],
        {:ok, "VERIFIED", 0}
      )

      # Note: Epic verification is NOT called because child task is ready and processed first

      Harness.Loop.run_cycle()

      # Epic should still be in_progress (child was processed instead of epic)
      assert {:ok, still_epic} = Yoke.Tasks.details(epic["id"])
      assert still_epic["status"] == "in_progress"
    end
  end
end
