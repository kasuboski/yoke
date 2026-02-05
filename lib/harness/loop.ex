defmodule Harness.Loop do
  @moduledoc """
  Orchestrates the Plan → Act → Verify loop as a GenServer.

  Runs on a tick interval to continuously process tasks.
  """

  use GenServer

  @tick_interval 5000

  # Compile-time check for test mode
  @test_mode Mix.env() == :test

  @doc """
  Starts the Loop GenServer.

  ## Examples

      iex> {:ok, pid} = Harness.Loop.start_link([])
      iex> is_pid(pid)
      true

  """
  def start_link(_opts) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  @doc """
  Triggers a single cycle of the Plan → Act → Verify loop.

  ## Examples

      iex> Yoke.Tasks.Database.reset!()
      iex> Harness.TestSupport.LLMMock.expect("Analyze the task graph", {:ok, "No new tasks needed"})
      iex> Harness.Loop.run_cycle()
      :ok

  """
  def run_cycle do
    GenServer.call(__MODULE__, :run_cycle)
  end

  @impl true
  def init(state) do
    unless @test_mode do
      schedule_tick()
    end

    {:ok, state}
  end

  @impl true
  def handle_call(:run_cycle, _from, state) do
    do_run_cycle()
    {:reply, :ok, state}
  end

  @impl true
  def handle_info(:tick, state) do
    do_run_cycle()
    schedule_tick()
    {:noreply, state}
  end

  defp do_run_cycle do
    case Yoke.Tasks.ready() do
      {:ok, []} ->
        case Yoke.Tasks.Repo.count_epics() do
          {:ok, 0} ->
            IO.puts("📋 No active epics. Run 'yoke add-epic' to create one.")

          {:ok, _count} ->
            IO.puts("🕵️ Planner: Analyzing project state...")
            Harness.Planner.run()

          {:error, _reason} ->
            IO.puts("📋 No active epics. Run 'yoke add-epic' to create one.")
        end

      {:ok, [item | _]} ->
        item_type = item["issue_type"]
        labels = item["labels"] || []

        cond do
          item_type == "epic" and "yoke-planned" not in labels ->
            IO.puts("🕵️ Planner: Planning epic #{item["id"]}...")
            Harness.Planner.plan_epic(item)

          item_type == "epic" ->
            IO.puts("🏁 Verifying epic #{item["id"]}...")
            verify_and_close_epic(item)

          true ->
            process_task(item)
        end
    end
  end

  defp process_task(task) do
    IO.puts("👷 Worker: Starting task #{task["id"]}...")

    case Harness.Worker.execute(task) do
      {:ok, _output} ->
        IO.puts("👮 Verifier: Checking task #{task["id"]}...")

        case Harness.Verifier.verify(task) do
          :ok ->
            IO.puts("✅ Task #{task["id"]} Closed.")
            Yoke.Tasks.close(task["id"])

          {:error, reason} ->
            IO.puts("❌ Task #{task["id"]} Failed: #{reason}")
        end

      {:error, err} ->
        IO.puts("💥 Worker execution failed: #{inspect(err)}")
    end
  end

  defp verify_and_close_epic(epic) do
    case Harness.Verifier.verify_epic(epic) do
      :ok ->
        IO.puts("✅ Epic #{epic["id"]} verified and closed.")
        Yoke.Tasks.close(epic["id"])

      {:error, reason} ->
        IO.puts("❌ Epic #{epic["id"]} verification failed: #{reason}")
    end
  end

  defp schedule_tick do
    Process.send_after(self(), :tick, @tick_interval)
  end
end
