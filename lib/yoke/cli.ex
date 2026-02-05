defmodule Yoke.CLI do
  @moduledoc """
  CLI entry point for yoke escript.

  Provides a command-line interface for running the yoke autonomous
  harness system.

  ## Commands

      yoke                    # Start the yoke harness loop
      yoke add-epic           # Create a new epic
      yoke --verify-config    # Verify configuration and exit

  ## Add-Epic Options

      --title TITLE          # Epic title (required)
      --description FILE|TEXT # Description from file or inline text
      --priority PRIORITY    # Priority (P0-P4, default: P2)
      --design TEXT          # Technical design notes
      --acceptance TEXT      # Acceptance criteria
      --labels LABELS        # Comma-separated labels
      --no-prompt            # Skip interactive prompts

  ## Examples

      yoke add-epic --title "Build Auth" --description @design.md
      yoke add-epic --title "API Design" <<EOF
      Design the REST API endpoints
      for user management.
      EOF

  """
  alias Yoke.Tasks

  @cli_options [
    strict: [
      title: :string,
      description: :string,
      priority: :string,
      design: :string,
      acceptance: :string,
      labels: :string,
      no_prompt: :boolean
    ]
  ]

  @doc """
  Main entry point for the escript.

  Starts the yoke application and runs indefinitely.

  ## Examples

      iex> Yoke.CLI.main([])
      # Starts the application and waits

  """
  def main(args) do
    Yoke.Config.load_from_env!()

    cond do
      "--verify-config" in args ->
        verify_config()

      args != [] and List.first(args) == "add-epic" ->
        handle_add_epic(args)

      true ->
        Application.ensure_all_started(:yoke)
        Process.sleep(:infinity)
    end
  end

  @spec handle_add_epic([String.t()]) :: no_return()
  defp handle_add_epic(["add-epic" | args]) do
    {opts, _rest, _errors} = OptionParser.parse(args, @cli_options)

    no_prompt = Keyword.get(opts, :no_prompt, false)

    title = opts[:title]

    cond do
      is_binary(title) and title != "" ->
        :ok

      no_prompt ->
        IO.puts("Error: --title is required")
        System.halt(1)

      true ->
        title =
          case IO.gets("Epic Title: ") do
            :eof -> ""
            data -> String.trim(data)
          end

        if title == "" do
          IO.puts("Error: Title cannot be empty")
          System.halt(1)
        end
    end

    description =
      case opts[:description] do
        nil when not no_prompt ->
          IO.puts("Description (Ctrl+D when done, Ctrl+C to cancel):")
          read_from_stdin()

        nil ->
          ""

        "@" <> _rest ->
          read_from_stdin()

        text ->
          text
      end

    design = opts[:design] || ""
    acceptance = opts[:acceptance] || ""

    priority =
      case opts[:priority] do
        nil -> "P2"
        p when p in ["P0", "P1", "P2", "P3", "P4"] -> p
        _ -> "P2"
      end

    labels =
      case opts[:labels] do
        nil -> []
        str -> String.split(str, ",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
      end

    Application.ensure_all_started(:yoke)

    task_opts =
      [
        issue_type: "epic",
        priority: priority,
        design: design,
        acceptance: acceptance,
        labels: labels
      ]
      |> Enum.reject(fn {_k, v} -> v == "" or v == [] end)

    case Tasks.create(title, description, nil, task_opts) do
      {:ok, epic} ->
        IO.puts("")
        IO.puts("Epic created: #{epic["id"]}")
        IO.puts("  Title: #{epic["title"]}")
        IO.puts("  Priority: #{epic["priority"]}")
        System.halt(0)

      {:error, reason} ->
        IO.puts("Error: Failed to create epic: #{inspect(reason)}")
        System.halt(1)
    end
  end

  defp read_from_stdin do
    stream = IO.stream(:stdio, :line)

    Enum.reduce(stream, "", fn line, acc ->
      acc <> line
    end)
    |> String.trim()
  end

  @spec verify_config() :: no_return()
  defp verify_config do
    IO.puts("Config verification:")
    IO.puts("  Provider: #{Application.get_env(:yoke, :active_llm_provider)}")

    IO.puts(
      "  OpenAI Key: #{if Application.get_env(:yoke, :openai_api_key), do: "[SET]", else: "[NOT SET]"}"
    )

    IO.puts("  OpenAI Model: #{Application.get_env(:yoke, :openai_model)}")
    IO.puts("  OpenAI Base: #{Application.get_env(:yoke, :openai_api_base)}")
    IO.puts("  Planner Verbose: #{Application.get_env(:yoke, :planner_verbose)}")
    System.halt(0)
  end
end
