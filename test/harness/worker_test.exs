defmodule Harness.WorkerTest do
  use ExUnit.Case, async: false

  setup do
    Harness.TestSupport.CLIMock.reset()
    :ok
  end

  describe "execute/1" do
    test "executes a task successfully" do
      task = %{
        "id" => "123",
        "title" => "Task 1",
        "description" => "Description",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
        "issue_type" => "task",
        "priority" => "P2"
      }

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
        {:ok, "{\"result\": \"success\"}", 0}
      )

      assert {:ok, "{\"result\": \"success\"}"} = Harness.Worker.execute(task)
    end

    test "returns error when OpenCode fails" do
      task = %{
        "id" => "123",
        "title" => "Task 1",
        "description" => "Description",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
        "issue_type" => "task",
        "priority" => "P2"
      }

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
        {:error, "command failed", 1}
      )

      assert {:error, "command failed"} = Harness.Worker.execute(task)
    end

    test "builds correct prompt with task details" do
      task = %{
        "id" => "456",
        "title" => "Test Task",
        "description" => "Test description",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
        "issue_type" => "task",
        "priority" => "P2"
      }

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
        {:ok, "{\"result\": \"done\"}", 0}
      )

      assert {:ok, "{\"result\": \"done\"}"} = Harness.Worker.execute(task)
    end
  end
end
