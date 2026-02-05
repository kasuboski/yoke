defmodule Harness.TestSupport.LLMMock do
  @moduledoc """
  Mock for LangChain LLM interactions to avoid calling external AI services.

  Tracks expected prompts and returns pre-configured responses including tool calls.
  """

  use Agent

  def start_link(_opts) do
    Agent.start_link(fn -> %{} end, name: __MODULE__)
  end

  @doc """
  Expects a specific prompt to be sent and returns a response.

  ## Examples

      iex> Harness.TestSupport.LLMMock.expect("Analyze the project", {:ok, "Create tasks"})
      :ok

  """
  def expect(prompt, response) do
    Agent.update(__MODULE__, &Map.put(&1, prompt, response))
  end

  @doc """
  Mocks LangChain.Chain.run to return configured responses.

  ## Examples

      iex> Harness.TestSupport.LLMMock.mock_chain_run("Analyze the project", %LangChain.Message{})
      %LangChain.Message{}

  """
  def mock_chain_run(prompt, _chain) do
    state = Agent.get(__MODULE__, & &1)

    # Find matching prompt (exact match or substring match)
    response =
      Enum.find(state, fn {key, _value} ->
        String.contains?(prompt, key) or key == prompt
      end)

    case response do
      {_key, response_value} ->
        response_value

      nil ->
        raise """
        Unexpected LLM prompt: #{inspect(String.slice(prompt, 0..100))}...

        Expected prompts:
        #{inspect(Map.keys(state))}
        """
    end
  end

  @doc """
  Expects a prompt and executes a tool callback function instead of returning a simple response.

  Used for testing LangChain tool calls where the LLM should invoke a tool with specific arguments.

  ## Examples

      iex> Harness.TestSupport.LLMMock.expect_with_tool("Analyze the graph", fn tools ->
      ...>   # Execute the create_task tool
      ...>   create_task = Enum.find(tools, &(&1.name == "create_task"))
      ...>   create_task.function.(%{"title" => "New Task", "description" => "Description"}, nil)
      ...>   {:ok, "Tool executed"}
      ...> end)
      :ok

  """
  def expect_with_tool(prompt, tool_callback) when is_function(tool_callback) do
    Agent.update(__MODULE__, &Map.put(&1, {:tool, prompt}, tool_callback))
  end

  @doc """
  Mocks LangChain.Chain.run with tool support to execute tool callbacks.

  ## Examples

      iex> Harness.TestSupport.LLMMock.mock_chain_run_with_tools("Analyze the project", tools, nil)
      {:ok, "Tool executed"}

  """
  def mock_chain_run_with_tools(prompt, tools, _chain) do
    state = Agent.get(__MODULE__, & &1)

    # Find matching tool callback
    tool_callback_entry =
      Enum.find(state, fn {key, _value} ->
        match?({:tool, prompt_key} when is_binary(prompt_key), key) and
          (String.contains?(prompt, elem(key, 1)) or elem(key, 1) == prompt)
      end)

    case tool_callback_entry do
      {{:tool, _prompt}, callback} when is_function(callback) ->
        callback.(tools)

      nil ->
        # Fall back to regular mock behavior
        mock_chain_run(prompt, nil)
    end
  end

  @doc """
  Resets all expected prompts.

  ## Examples

      iex> Harness.TestSupport.LLMMock.reset()
      :ok

  """
  def reset do
    Agent.update(__MODULE__, fn _ -> %{} end)
  end
end
