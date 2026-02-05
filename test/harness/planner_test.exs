defmodule Harness.PlannerTest do
  @moduledoc """
  Tests for the Planner component.

  Uses LLMMock for LangChain interactions and real database for task operations.
  """

  use ExUnit.Case, async: false

  alias Yoke.Tasks.Database

  setup do
    Database.reset!()
    Harness.TestSupport.LLMMock.reset()
    :ok
  end

  describe "run/0" do
    test "returns ok when no tasks need to be created" do
      # Mock the LLM to return no tasks needed
      Harness.TestSupport.LLMMock.expect(
        "Analyze the task graph",
        {:ok, "No new tasks needed"}
      )

      assert {:ok, []} = Harness.Planner.run()
    end

    test "creates tasks via tool execution" do
      # Mock the LLM to execute the create_task tool
      Harness.TestSupport.LLMMock.expect_with_tool(
        "Analyze the task graph",
        fn tools ->
          create_task_tool = Enum.find(tools, fn tool -> tool.name == "create_task" end)

          create_task_tool.function.(
            %{
              "title" => "Implement feature X",
              "description" => "Add the new feature",
              "parent_id" => nil
            },
            nil
          )

          {:ok, "Tool executed successfully"}
        end
      )

      assert {:ok, [task]} = Harness.Planner.run()
      assert task["title"] == "Implement feature X"
      assert task["description"] == "Add the new feature"
    end

    test "returns error when LLM call fails" do
      Harness.TestSupport.LLMMock.expect(
        "Analyze the task graph",
        {:error, "LLM failed"}
      )

      assert {:error, "LLM failed"} = Harness.Planner.run()
    end

    test "creates tasks with parent IDs via tool execution" do
      # Create a parent task first
      {:ok, parent} = Yoke.Tasks.create("Parent Task", "Main objective")

      Harness.TestSupport.LLMMock.expect_with_tool(
        "Analyze the task graph",
        fn tools ->
          create_task_tool = Enum.find(tools, fn tool -> tool.name == "create_task" end)

          # Create child with parent_id
          create_task_tool.function.(
            %{
              "title" => "Child Task",
              "description" => "Sub-task",
              "parent_id" => parent["id"]
            },
            nil
          )

          {:ok, "Tool executed successfully"}
        end
      )

      assert {:ok, [child]} = Harness.Planner.run()
      assert child["parent_id"] == parent["id"]
    end

    test "handles tool execution errors gracefully" do
      Harness.TestSupport.LLMMock.expect_with_tool(
        "Analyze the task graph",
        fn tools ->
          create_task_tool = Enum.find(tools, fn tool -> tool.name == "create_task" end)

          # This should return an error but not crash
          result =
            create_task_tool.function.(
              %{
                "title" => "",
                "description" => "Will fail validation",
                "parent_id" => nil
              },
              nil
            )

          assert {:error, _} = result
          {:ok, "Tool handled error"}
        end
      )

      # Should complete without crashing, even though task creation failed
      assert {:ok, []} = Harness.Planner.run()
    end
  end

  describe "plan_epic/1" do
    test "plans tasks for an unplanned epic" do
      # Create an epic
      {:ok, epic} = Yoke.Tasks.create("Build API", "Create REST API", nil, issue_type: "epic")

      Harness.TestSupport.LLMMock.expect_with_tool(
        "Plan tasks for epic",
        fn tools ->
          create_task_tool = Enum.find(tools, fn tool -> tool.name == "create_task" end)

          create_task_tool.function.(
            %{
              "title" => "Setup routes",
              "description" => "Create route handlers"
            },
            nil
          )

          {:ok, "Epic planned successfully"}
        end
      )

      assert {:ok, [task]} = Harness.Planner.plan_epic(epic)
      assert task["parent_id"] == epic["id"]

      # Verify epic was updated
      assert {:ok, updated_epic} = Yoke.Tasks.details(epic["id"])
      assert updated_epic["status"] == "in_progress"
      assert "yoke-planned" in updated_epic["labels"]
    end

    test "returns already_planned for epic with yoke-planned label" do
      # Create an epic and add the yoke-planned label
      {:ok, epic} =
        Yoke.Tasks.create("Already Planned", "Done", nil,
          issue_type: "epic",
          labels: ["yoke-planned"]
        )

      # Should not make any LLM calls
      assert {:ok, :already_planned} = Harness.Planner.plan_epic(epic)
    end

    test "creates multiple tasks for epic" do
      {:ok, epic} = Yoke.Tasks.create("Big Feature", "Complex work", nil, issue_type: "epic")

      Harness.TestSupport.LLMMock.expect_with_tool(
        "Plan tasks for epic",
        fn tools ->
          create_task_tool = Enum.find(tools, fn tool -> tool.name == "create_task" end)

          create_task_tool.function.(
            %{"title" => "Task 1", "description" => "First task"},
            nil
          )

          create_task_tool.function.(
            %{"title" => "Task 2", "description" => "Second task"},
            nil
          )

          {:ok, "All tasks created"}
        end
      )

      assert {:ok, tasks} = Harness.Planner.plan_epic(epic)
      assert length(tasks) == 2
    end

    test "handles epic planning failure" do
      {:ok, epic} = Yoke.Tasks.create("Failing Epic", "Will fail", nil, issue_type: "epic")

      Harness.TestSupport.LLMMock.expect(
        "Plan tasks for epic",
        {:error, "LLM planning failed"}
      )

      assert {:error, "LLM planning failed"} = Harness.Planner.plan_epic(epic)
    end
  end
end
