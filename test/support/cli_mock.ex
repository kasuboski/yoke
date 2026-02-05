defmodule Harness.TestSupport.CLIMock do
  @moduledoc """
  Mock for CLI command execution to avoid calling external commands in tests.

  Maintains a FIFO queue of expectations that are consumed in order.
  """

  use Agent

  def start_link(_opts) do
    Agent.start_link(fn -> [] end, name: __MODULE__)
  end

  @doc """
  Adds an expectation to the queue (appended to end).

  Expectations are consumed in FIFO order when mock_system_cmd is called.
  """
  def expect(cmd, args, response) do
    expectation = {{cmd, args}, response}
    Agent.update(__MODULE__, &(&1 ++ [expectation]))
  end

  @doc """
  Consumes the next expectation from the queue and returns its response.

  Supports both System.cmd (list args) and System.shell (string command).
  """
  def mock_system_cmd(cmd, args) do
    mock(cmd, args)
  end

  def mock_shell(cmd_string) do
    mock("shell", cmd_string)
  end

  defp mock(cmd, args_or_cmdstring) do
    case Agent.get_and_update(__MODULE__, fn
           [] -> {nil, []}
           [head | tail] -> {head, tail}
         end) do
      nil ->
        raise """
        Unexpected CLI command: #{cmd} #{inspect(args_or_cmdstring)}

        No expectations remaining in queue.
        """

      {{expected_cmd, expected_args_or_cmdstring}, response} ->
        if cmd == expected_cmd and args_or_cmdstring == expected_args_or_cmdstring do
          response
        else
          raise """
          Unexpected CLI command: #{cmd} #{inspect(args_or_cmdstring)}

          Expected: #{expected_cmd} #{inspect(expected_args_or_cmdstring)}
          """
        end
    end
  end

  @doc """
  Resets the queue (clears all expectations).
  """
  def reset do
    Agent.update(__MODULE__, fn _ -> [] end)
  end
end
