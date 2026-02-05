defmodule Yoke.TasksTest do
  @moduledoc """
  Tests for the Yoke.Tasks API.

  These tests verify the pure Elixir task tracker implementation
  that replaces the Beads CLI wrapper.
  """

  use ExUnit.Case, async: false

  alias Yoke.Tasks.Database

  setup do
    # Reset database before each test
    Database.reset!()
    :ok
  end

  describe "ready/0" do
    test "returns empty list when no tasks are ready" do
      assert {:ok, []} = Yoke.Tasks.ready()
    end

    test "returns ready tasks (open, not blocked)" do
      # Create an open task
      {:ok, task} = Yoke.Tasks.create("Ready Task", "Description")

      # It should be ready (open with no dependencies)
      assert {:ok, [ready]} = Yoke.Tasks.ready()
      assert ready["id"] == task["id"]
      assert ready["title"] == "Ready Task"
    end

    test "excludes closed tasks from ready list" do
      # Create and close a task
      {:ok, task} = Yoke.Tasks.create("Closed Task", "Description")
      {:ok, _} = Yoke.Tasks.close(task["id"])

      # It should not appear in ready list
      assert {:ok, []} = Yoke.Tasks.ready()
    end

    test "excludes blocked tasks from ready list" do
      # Create two tasks where task2 depends on task1
      {:ok, task1} = Yoke.Tasks.create("Task 1", "First task")
      {:ok, task2} = Yoke.Tasks.create("Task 2", "Second task")

      # Add blocking dependency
      {:ok, _} = Yoke.Tasks.add_dependency(task2["id"], task1["id"], "blocks")

      # Only task1 should be ready (task2 is blocked)
      assert {:ok, [ready]} = Yoke.Tasks.ready()
      assert ready["id"] == task1["id"]
    end
  end

  describe "export/0" do
    test "returns empty list when no tasks exist" do
      assert {:ok, []} = Yoke.Tasks.export()
    end

    test "returns all tasks" do
      {:ok, task1} = Yoke.Tasks.create("Task 1", "Description 1")
      {:ok, task2} = Yoke.Tasks.create("Task 2", "Description 2")

      assert {:ok, tasks} = Yoke.Tasks.export()
      assert length(tasks) == 2
      assert Enum.any?(tasks, &(&1["id"] == task1["id"]))
      assert Enum.any?(tasks, &(&1["id"] == task2["id"]))
    end
  end

  describe "create/3,4" do
    test "creates a task without parent" do
      assert {:ok, task} = Yoke.Tasks.create("New Task", "Description")
      assert task["title"] == "New Task"
      assert task["description"] == "Description"
      assert task["status"] == "open"
      assert task["issue_type"] == "task"
      assert task["priority"] == "P2"
      assert String.starts_with?(task["id"], "task-")
    end

    test "creates a task with parent" do
      {:ok, parent} = Yoke.Tasks.create("Parent Task", "Parent description")
      {:ok, child} = Yoke.Tasks.create("Child Task", "Child description", parent["id"])

      assert child["parent_id"] == parent["id"]
    end

    test "creates an epic with priority" do
      assert {:ok, epic} =
               Yoke.Tasks.create("Epic", "Epic description", nil,
                 issue_type: "epic",
                 priority: "P1"
               )

      assert epic["issue_type"] == "epic"
      assert epic["priority"] == "P1"
      assert String.starts_with?(epic["id"], "epic-")
    end

    test "creates a task with labels" do
      assert {:ok, task} =
               Yoke.Tasks.create("Task with labels", "Description", nil,
                 labels: ["frontend", "urgent"]
               )

      # Labels should be in the returned task
      assert task["labels"] == ["frontend", "urgent"]
    end

    test "creates a task with full metadata" do
      assert {:ok, task} =
               Yoke.Tasks.create("Full Task", "Full description", nil,
                 issue_type: "task",
                 priority: "P0",
                 labels: ["backend", "critical"],
                 assignee: "dev@example.com",
                 design: "Technical design notes",
                 acceptance: "Acceptance criteria",
                 notes: "Additional context",
                 estimate: 120
               )

      assert task["issue_type"] == "task"
      assert task["priority"] == "P0"
      assert task["assignee"] == "dev@example.com"
      assert task["design"] == "Technical design notes"
      assert task["acceptance"] == "Acceptance criteria"
      assert task["notes"] == "Additional context"
      assert task["estimate"] == 120
    end

    test "creates a bug with high priority" do
      assert {:ok, bug} =
               Yoke.Tasks.create("Bug", "Bug description", nil,
                 issue_type: "bug",
                 priority: "P0",
                 labels: ["critical", "regression"]
               )

      assert bug["issue_type"] == "bug"
      assert bug["priority"] == "P0"
    end

    test "creates a chore with low priority" do
      assert {:ok, chore} =
               Yoke.Tasks.create("Chore", "Maintenance task", nil,
                 issue_type: "chore",
                 priority: "P3",
                 labels: ["refactor", "cleanup"]
               )

      assert chore["issue_type"] == "chore"
      assert chore["priority"] == "P3"
    end

    test "ignores nil and empty values in opts" do
      assert {:ok, task} =
               Yoke.Tasks.create("Simple Task", "Desc", nil,
                 issue_type: nil,
                 priority: nil,
                 labels: nil,
                 assignee: "",
                 estimate: nil
               )

      assert task["issue_type"] == "task"
      assert task["priority"] == "P2"
    end
  end

  describe "details/1" do
    test "returns task details" do
      {:ok, created} = Yoke.Tasks.create("Task Title", "Description")
      assert {:ok, details} = Yoke.Tasks.details(created["id"])

      assert details["id"] == created["id"]
      assert details["title"] == "Task Title"
      assert details["status"] == "open"
    end

    test "returns not_found for nonexistent task" do
      assert {:error, :not_found} = Yoke.Tasks.details("nonexistent-id")
    end

    test "includes labels in details" do
      {:ok, task} = Yoke.Tasks.create("Task", "Desc", nil, labels: ["bug"])
      assert {:ok, details} = Yoke.Tasks.details(task["id"])

      assert "bug" in details["labels"]
    end
  end

  describe "update_status/2" do
    test "updates task status to in_progress" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      assert {:ok, updated} = Yoke.Tasks.update_status(task["id"], "in_progress")

      assert updated["status"] == "in_progress"
      assert updated["id"] == task["id"]
    end

    test "updates task status to closed" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      assert {:ok, updated} = Yoke.Tasks.update_status(task["id"], "closed")

      assert updated["status"] == "closed"
      assert updated["closed_at"] != nil
    end

    test "returns not_found for nonexistent task" do
      assert {:error, :not_found} = Yoke.Tasks.update_status("nonexistent", "closed")
    end
  end

  describe "add_labels/2" do
    test "adds single label to task" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      assert {:ok, 1} = Yoke.Tasks.add_labels(task["id"], ["yoke-planned"])

      # Verify via details
      assert {:ok, details} = Yoke.Tasks.details(task["id"])
      assert "yoke-planned" in details["labels"]
    end

    test "adds multiple labels to task" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      assert {:ok, 2} = Yoke.Tasks.add_labels(task["id"], ["yoke-planned", "epic"])

      assert {:ok, details} = Yoke.Tasks.details(task["id"])
      assert "yoke-planned" in details["labels"]
      assert "epic" in details["labels"]
    end

    test "ignores duplicate labels" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      Yoke.Tasks.add_labels(task["id"], ["label1"])

      # Adding same label again should be ignored
      assert {:ok, 0} = Yoke.Tasks.add_labels(task["id"], ["label1"])
    end
  end

  describe "close/1" do
    test "closes a task successfully" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      assert {:ok, closed} = Yoke.Tasks.close(task["id"])

      assert closed["status"] == "closed"
      assert closed["id"] == task["id"]
    end

    test "returns not_found for nonexistent task" do
      assert {:error, :not_found} = Yoke.Tasks.close("nonexistent")
    end
  end

  describe "add_comment/3" do
    test "adds comment to task" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      assert {:ok, comment} = Yoke.Tasks.add_comment(task["id"], "Working on this", "dev")

      assert comment["text"] == "Working on this"
      assert comment["author"] == "dev"
      assert comment["issue_id"] == task["id"]
      assert comment["id"] != nil
    end
  end

  describe "add_dependency/3" do
    test "creates dependency between tasks" do
      {:ok, task1} = Yoke.Tasks.create("Task 1", "First")
      {:ok, task2} = Yoke.Tasks.create("Task 2", "Second")

      assert {:ok, dep} = Yoke.Tasks.add_dependency(task2["id"], task1["id"], "blocks")

      assert dep["issue_id"] == task2["id"]
      assert dep["depends_on_id"] == task1["id"]
      assert dep["type"] == "blocks"
    end

    test "prevents self-dependency" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")

      assert {:error, "issue cannot depend on itself"} =
               Yoke.Tasks.add_dependency(task["id"], task["id"], "blocks")
    end
  end

  describe "children/1" do
    test "returns child issues" do
      {:ok, epic} = Yoke.Tasks.create("Epic", "Epic description", nil, issue_type: "epic")
      {:ok, child1} = Yoke.Tasks.create("Child 1", "First child", epic["id"])
      {:ok, child2} = Yoke.Tasks.create("Child 2", "Second child", epic["id"])

      assert {:ok, children} = Yoke.Tasks.children(epic["id"])
      assert length(children) == 2
      assert Enum.any?(children, &(&1["id"] == child1["id"]))
      assert Enum.any?(children, &(&1["id"] == child2["id"]))
    end

    test "returns empty list when no children" do
      {:ok, task} = Yoke.Tasks.create("Task", "Description")
      assert {:ok, []} = Yoke.Tasks.children(task["id"])
    end
  end
end
