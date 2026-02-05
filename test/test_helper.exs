# IMPORTANT: Configure database path before app starts
# This must happen before ExUnit.start() which may trigger app startup
Application.put_env(:yoke, :db_path, ":memory:")

ExUnit.start()

# Start test support agents for mocking
{:ok, _cli_pid} = Harness.TestSupport.CLIMock.start_link([])
{:ok, _llm_pid} = Harness.TestSupport.LLMMock.start_link([])

# Start the application (which will start the Database with in-memory mode)
Application.ensure_all_started(:yoke)

# Ensure database is fresh for tests
Yoke.Tasks.Database.reset!()
