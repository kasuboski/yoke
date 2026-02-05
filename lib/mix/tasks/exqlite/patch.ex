defmodule Mix.Tasks.Exqlite.Patch do
  @moduledoc """
  Apply the exqlite NIF patch to support escript mode.

  This patches the exqlite dependency to extract the NIF library from the escript
  archive at runtime, which is necessary because NIFs cannot be loaded from
  inside escript archives.

  Run this task after `mix deps.get`:

      mix exqlite.patch

  """
  @shortdoc "Apply the exqlite NIF patch"
  use Mix.Task

  @impl Mix.Task
  def run(_) do
    unless File.exists?("patch/sqlite3_nif.ex") do
      raise "Patch file not found: patch/sqlite3_nif.ex"
    end

    File.mkdir_p!("deps/exqlite/lib/exqlite")

    case File.cp("patch/sqlite3_nif.ex", "deps/exqlite/lib/exqlite/sqlite3_nif.ex") do
      :ok ->
        IO.puts("Applied exqlite NIF patch")
        IO.puts("Patched: deps/exqlite/lib/exqlite/sqlite3_nif.ex")

      {:error, reason} ->
        raise "Failed to apply patch: #{inspect(reason)}"
    end
  end
end
