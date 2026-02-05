defmodule Harness.CLI.OpenCode do
  require Logger

  @moduledoc """
  CLI wrapper for OpenCode AI agent commands.

  Provides functions to interact with the OpenCode CLI for AI-powered coding tasks.
  """

  @test_mode Mix.env() == :test

  @doc """
  Runs OpenCode with the given prompt.

  ## Parameters
    - prompt: The prompt to send to OpenCode
    - opts: Optional keyword arguments for additional flags

  ## Examples

      iex> Harness.TestSupport.CLIMock.expect("bunx", ["opencode-ai", "run", "Hello", "--format", "json", "--model", "zai-coding-plan/glm-4.7"], {:ok, "{\"result\": \"success\"}", 0})
      iex> Harness.CLI.OpenCode.run("Hello")
      {:ok, "{\"result\": \"success\"}"}

      iex> Harness.TestSupport.CLIMock.expect("bunx", ["opencode-ai", "run", "Hello", "World", "--format", "json", "--custom", "option", "--model", "zai-coding-plan/glm-4.7"], {:ok, "{\"result\": \"success\"}", 0})
      iex> Harness.CLI.OpenCode.run("Hello World", custom: "option")
      {:ok, "{\"result\": \"success\"}"}

  """
  def run(prompt, opts \\ []) do
    config_path = "config/worker_profile.json"

    args = [
      "opencode-ai",
      "run",
      "--format",
      "json"
    ]

    args =
      Enum.reduce(opts, args, fn {key, value}, acc ->
        acc ++ ["--#{key}", to_string(value)]
      end)

    escript_dir =
      case System.argv() do
        [escript_path | _] -> Path.dirname(escript_path)
        _ -> elem(File.cwd(), 1)
      end

    config_path =
      if File.exists?(config_path) do
        config_path
      else
        Path.join(escript_dir, config_path)
      end

    model =
      case File.read(config_path) do
        {:ok, content} ->
          case Jason.decode(content) do
            {:ok, %{"model" => model}} -> model
            _ -> nil
          end

        _ ->
          Logger.warning("OpenCode: could not read config at #{config_path}")
          nil
      end

    args = if model, do: args ++ ["--model", model], else: args

    Logger.info("OpenCode: executing bunx command")
    if model, do: Logger.info("OpenCode: using model #{model}")
    Logger.debug("OpenCode: command: bunx #{Enum.join(args, " ")} . -f <prompt_file>")

    env = clean_env(config_path)

    case run_with_file_prompt(prompt, args, env) do
      {:ok, output} ->
        Logger.info("OpenCode: completed successfully")
        Logger.debug("OpenCode: output preview: #{String.slice(output, 0, 200)}...")
        {:ok, output}

      {:error, reason} ->
        Logger.error("OpenCode: failed - #{reason}")
        {:error, reason}
    end
  end

  @dialyzer {:nowarn_function, run_test_mode: 2}
  defp run_with_file_prompt(prompt, args, env) do
    if @test_mode do
      run_test_mode(prompt, args)
    else
      run_production_mode(prompt, args, env)
    end
  end

  defp run_test_mode(_prompt, args) do
    case Harness.TestSupport.CLIMock.mock_system_cmd("bunx", args) do
      {:ok, output, exit_code} when exit_code == 0 ->
        {:ok, output}

      {:error, reason, _exit_code} ->
        {:error, reason}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp run_production_mode(prompt, args, env) do
    temp_file =
      Path.join(System.tmp_dir!(), "opencode_prompt_#{:os.system_time(:millisecond)}.txt")

    try do
      File.write!(temp_file, prompt)

      cmd = Enum.join(["bunx" | args], " ") <> " . -f #{temp_file}"

      case System.shell(cmd, stderr_to_stdout: true, env: env, close_stdin: true) do
        {output, 0} ->
          {:ok, output}

        {output, exit_code} ->
          {:error, "Command failed with exit code #{exit_code}: #{output}"}
      end
    after
      File.rm!(temp_file)
    end
  end

  defp clean_env(config_path) do
    base_env =
      System.get_env()
      |> Map.to_list()
      |> Enum.map(&{elem(&1, 0), elem(&1, 1)})

    excluded_vars = ["YOKE_LLM_PROVIDER", "OPENAI_API_KEY", "OPENAI_API_BASE", "OPENAI_MODEL"]

    env =
      Enum.reject(base_env, fn {key, _} -> key in excluded_vars end)
      |> Keyword.put(:OPENCODE_CONFIG, config_path)

    for {k, v} <- env, do: {to_string(k), v}
  end
end
