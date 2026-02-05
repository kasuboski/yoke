defmodule Harness.TestSupport.Mocks do
  @moduledoc """
  Mock utilities for testing external dependencies.

  Provides helpers for mocking CLI commands and LLM interactions.
  """

  @doc """
  Configures CLI command expectations for tests.

  ## Examples

      iex> Harness.TestSupport.Mocks.expect_cli_command("bd", ["ready", "--json"], {:ok, "[]"})
      :ok

  """
  def expect_cli_command(cmd, args, response) do
    Harness.TestSupport.CLIMock.expect(cmd, args, response)
  end

  @doc """
  Configures LLM response expectations for tests.

  ## Examples

      iex> Harness.TestSupport.Mocks.expect_llm_response("Create a task", {:ok, %{"tool_calls" => []}})
      :ok

  """
  def expect_llm_response(prompt, response) do
    Harness.TestSupport.LLMMock.expect(prompt, response)
  end

  @doc """
  Resets all mock expectations between tests.

  ## Examples

      iex> Harness.TestSupport.Mocks.reset()
      :ok

  """
  def reset do
    Harness.TestSupport.CLIMock.reset()
    Harness.TestSupport.LLMMock.reset()
  end
end
