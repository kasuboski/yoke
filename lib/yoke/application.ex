defmodule Yoke.Application do
  @moduledoc """
  Yoke autonomous Elixir harness application.

  Manages the Plan → Act → Verify loop using internal task tracker and OpenCode.
  """

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      Yoke.Tasks.Database,
      Harness.Loop
    ]

    opts = [strategy: :one_for_one, name: Yoke.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
