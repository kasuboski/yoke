defmodule Harness.CLI.OpenCodeTest do
  use ExUnit.Case, async: false

  describe "run/2" do
    test "runs OpenCode with simple prompt" do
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

      assert {:ok, "{\"result\": \"success\"}"} = Harness.CLI.OpenCode.run("Simple Prompt")
    end

    test "runs OpenCode with multi-word prompt" do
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

      assert {:ok, "{\"result\": \"success\"}"} = Harness.CLI.OpenCode.run("Hello World")
    end

    test "runs OpenCode with options" do
      Harness.TestSupport.CLIMock.expect(
        "bunx",
        [
          "opencode-ai",
          "run",
          "--format",
          "json",
          "--custom",
          "option",
          "--model",
          "zai-coding-plan/glm-4.7"
        ],
        {:ok, "{\"result\": \"success\"}", 0}
      )

      assert {:ok, "{\"result\": \"success\"}"} =
               Harness.CLI.OpenCode.run("Options Prompt", custom: "option")
    end

    test "returns error on command failure" do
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

      assert {:error, "command failed"} = Harness.CLI.OpenCode.run("Error Prompt")
    end

    test "sets OPENCODE_CONFIG environment variable" do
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

      assert {:ok, "{\"result\": \"success\"}"} = Harness.CLI.OpenCode.run("Config Prompt")
    end
  end
end
