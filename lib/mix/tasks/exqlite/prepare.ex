defmodule Mix.Tasks.Exqlite.Prepare do
  @moduledoc """
  Prepare exqlite for escript builds.

  This task:
  1. Compiles the exqlite NIF
  2. Copies it to deps/exqlite/priv/ for escript bundling
  3. Applies the escript-aware NIF patch

  Run this task before building an escript:

      mix exqlite.prepare

  """
  @shortdoc "Prepare exqlite for escript builds"
  use Mix.Task

  @impl Mix.Task
  def run(_) do
    IO.puts("Preparing exqlite for escript build...")

    # Step 1: Compile exqlite NIF
    IO.puts("Compiling exqlite NIF...")
    Mix.Task.run("deps.compile", ["--no-deps-check", "exqlite"])

    # Step 2: Copy NIF to deps/exqlite/priv/
    priv_dir = "deps/exqlite/priv"
    File.mkdir_p!(priv_dir)

    nif_source = "_build/prod/lib/exqlite/priv/sqlite3_nif.so"
    nif_dest = Path.join(priv_dir, "sqlite3_nif.so")

    if File.exists?(nif_source) do
      File.cp!(nif_source, nif_dest)
      IO.puts("Copied NIF to #{nif_dest}")
    else
      raise "NIF not found at #{nif_source}"
    end

    # Step 3: Apply the patch
    unless File.exists?("patch/sqlite3_nif.ex") do
      raise "Patch file not found: patch/sqlite3_nif.ex"
    end

    File.mkdir_p!("deps/exqlite/lib/exqlite")

    case File.cp("patch/sqlite3_nif.ex", "deps/exqlite/lib/exqlite/sqlite3_nif.ex") do
      :ok ->
        IO.puts("Applied exqlite NIF patch")

      {:error, reason} ->
        raise "Failed to apply patch: #{inspect(reason)}"
    end

    IO.puts("Exqlite prepared for escript build!")
  end
end
