defmodule Harness.VerifierTest do
  use ExUnit.Case, async: false

  setup do
    Harness.TestSupport.CLIMock.reset()
    :ok
  end

  describe "verify/1" do
    test "returns :ok when verification succeeds" do
      task = %{
        "id" => "123",
        "title" => "Task 1",
        "issue_type" => "task",
        "description" => "Description",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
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
        {:ok, "VERIFIED", 0}
      )

      assert :ok = Harness.Verifier.verify(task)
    end

    test "returns error with reason when verification fails" do
      task = %{
        "id" => "123",
        "title" => "Task 1",
        "issue_type" => "task",
        "description" => "Description",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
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
        {:ok, "FAILED: Tests do not pass", 0}
      )

      assert {:error, "Verification failed: Tests do not pass"} = Harness.Verifier.verify(task)
    end

    test "returns error when OpenCode fails" do
      task = %{
        "id" => "123",
        "title" => "Task 1",
        "issue_type" => "task",
        "description" => "Description",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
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

      assert {:error, "command failed"} = Harness.Verifier.verify(task)
    end

    test "returns error for non-verified output" do
      task = %{
        "id" => "456",
        "title" => "Test Task",
        "issue_type" => "task",
        "description" => "Test description",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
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
        {:ok, "Some other response", 0}
      )

      assert {:error, "Verification failed: Some other response"} = Harness.Verifier.verify(task)
    end
  end

  describe "verify_epic/1" do
    test "returns :ok when epic acceptance criteria are met" do
      epic = %{
        "id" => "epic-1",
        "title" => "Build API",
        "issue_type" => "epic",
        "description" => "Create REST API",
        "acceptance" => "API returns 200",
        "notes" => "",
        "design" => "",
        "priority" => "P1"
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
        {:ok, "VERIFIED", 0}
      )

      assert :ok = Harness.Verifier.verify_epic(epic)
    end

    test "returns error when epic acceptance criteria not met" do
      epic = %{
        "id" => "epic-2",
        "title" => "Build UI",
        "issue_type" => "epic",
        "description" => "Create user interface",
        "acceptance" => "All buttons work",
        "notes" => "",
        "design" => "",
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
        {:ok, "FAILED: Some buttons don't work", 0}
      )

      assert {:error, "Verification failed: Some buttons don't work"} =
               Harness.Verifier.verify_epic(epic)
    end

    test "returns error when OpenCode fails for epic" do
      epic = %{
        "id" => "epic-3",
        "title" => "Build Database",
        "issue_type" => "epic",
        "description" => "Setup database",
        "acceptance" => "Schema defined",
        "notes" => "",
        "design" => "",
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
        {:error, "OpenCode connection failed", 1}
      )

      assert {:error, "OpenCode connection failed"} = Harness.Verifier.verify_epic(epic)
    end

    test "handles epic without acceptance criteria" do
      epic = %{
        "id" => "epic-4",
        "title" => "Simple Task",
        "issue_type" => "epic",
        "description" => "Just do it",
        "acceptance" => "",
        "notes" => "",
        "design" => "",
        "priority" => "P3"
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
        {:ok, "VERIFIED", 0}
      )

      assert :ok = Harness.Verifier.verify_epic(epic)
    end
  end
end
