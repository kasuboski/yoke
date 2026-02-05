defmodule Yoke.Tasks.Database do
  @moduledoc """
  Manages SQLite database connections and schema for the task tracker.

  Supports both file-based and in-memory databases. Schema is created
  automatically on connection initialization.

  ## Configuration

  Database path is configured via Application config:

      config :yoke, :db_path, System.get_env("YOKE_DB_PATH") || ".yoke/tasks.db"

  For tests, use `:memory:` to get an isolated in-memory database:

      config :yoke, :db_path, ":memory:"
  """

  use GenServer
  require Logger

  alias Exqlite.Sqlite3

  @schema_version 1

  @doc """
  Starts the Database GenServer with the configured database path.

  ## Examples

      iex> {:ok, _pid} = Yoke.Tasks.Database.start_link([])

  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    db_path = Keyword.get(opts, :db_path, default_db_path())
    GenServer.start_link(__MODULE__, db_path, name: __MODULE__)
  end

  @doc """
  Returns the default database path from Application config.
  """
  @spec default_db_path() :: String.t()
  def default_db_path do
    Application.get_env(:yoke, :db_path, ".yoke/tasks.db")
  end

  @doc """
  Executes a SQL query and returns all results.

  ## Examples

      iex> Yoke.Tasks.Database.query("SELECT * FROM issues WHERE status = ?", ["open"])
      {:ok, [%{id: "task-123", title: "Example"}]}

  """
  @spec query(String.t(), list()) :: {:ok, list(map())} | {:error, term()}
  def query(sql, params \\ []) do
    GenServer.call(__MODULE__, {:query, sql, params})
  end

  @doc """
  Executes a SQL statement that modifies data (INSERT, UPDATE, DELETE).

  Returns the number of rows affected.

  ## Examples

      iex> Yoke.Tasks.Database.execute("INSERT INTO issues (id, title) VALUES (?, ?)", ["task-123", "Example"])
      {:ok, 1}

  """
  @spec execute(String.t(), list()) :: {:ok, integer()} | {:error, term()}
  def execute(sql, params \\ []) do
    GenServer.call(__MODULE__, {:execute, sql, params})
  end

  @doc """
  Executes multiple statements in a transaction.

  All statements must succeed for the transaction to commit.

  ## Examples

      iex> Yoke.Tasks.Database.transaction([
      ...>   {"INSERT INTO issues (id, title) VALUES (?, ?)", ["task-1", "Task 1"]},
      ...>   {"INSERT INTO issues (id, title) VALUES (?, ?)", ["task-2", "Task 2"]}
      ...> ])
      {:ok, [1, 1]}

  """
  @spec transaction(list({String.t(), list()})) :: {:ok, list()} | {:error, term()}
  def transaction(statements) do
    GenServer.call(__MODULE__, {:transaction, statements})
  end

  @doc """
  Resets the database by closing and reopening the connection.

  For in-memory databases, this creates a fresh empty database.
  For file-based databases, this just reconnects.

  ## Examples

      iex> Yoke.Tasks.Database.reset!()
      :ok

  """
  @spec reset!() :: :ok
  def reset! do
    GenServer.call(__MODULE__, :reset)
  end

  @doc """
  Returns the last inserted row id.

  ## Examples

      iex> Yoke.Tasks.Database.last_insert_rowid()
      {:ok, 42}

  """
  @spec last_insert_rowid() :: {:ok, integer()} | {:error, term()}
  def last_insert_rowid do
    GenServer.call(__MODULE__, :last_insert_rowid)
  end

  # GenServer Callbacks

  @impl true
  def init(db_path) do
    case connect_and_init(db_path) do
      {:ok, conn} ->
        Logger.info("Yoke.Tasks.Database initialized: #{db_path}")
        {:ok, %{conn: conn, path: db_path}}

      {:error, reason} ->
        Logger.error("Failed to initialize database: #{inspect(reason)}")
        {:stop, reason}
    end
  end

  @impl true
  def handle_call({:query, sql, params}, _from, %{conn: conn} = state) do
    result = do_query(conn, sql, params)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:execute, sql, params}, _from, %{conn: conn} = state) do
    result = do_execute(conn, sql, params)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:transaction, statements}, _from, %{conn: conn} = state) do
    result = do_transaction(conn, statements)
    {:reply, result, state}
  end

  @impl true
  def handle_call(:reset, _from, %{conn: conn, path: path} = state) do
    Sqlite3.close(conn)

    # Delete the database file if it exists (not :memory:)
    if path != ":memory:" && File.exists?(path) do
      File.rm!(path)
    end

    case connect_and_init(path) do
      {:ok, new_conn} ->
        {:reply, :ok, %{state | conn: new_conn}}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  @impl true
  def handle_call(:last_insert_rowid, _from, %{conn: conn} = state) do
    {:ok, rowid} = Sqlite3.last_insert_rowid(conn)
    {:reply, {:ok, rowid}, state}
  end

  # Private Functions

  defp connect_and_init(":memory:") do
    case Sqlite3.open(":memory:") do
      {:ok, conn} ->
        case create_schema(conn) do
          :ok -> {:ok, conn}
          {:error, reason} -> {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp connect_and_init(path) do
    dir = Path.dirname(path)

    unless File.exists?(dir) do
      File.mkdir_p!(dir)
    end

    case Sqlite3.open(path) do
      {:ok, conn} ->
        case create_schema(conn) do
          :ok -> {:ok, conn}
          {:error, reason} -> {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp create_schema(conn) do
    schema_sql = """
    -- Issues table
    CREATE TABLE IF NOT EXISTS issues (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL CHECK(length(title) <= 500),
        description TEXT NOT NULL DEFAULT '',
        design TEXT NOT NULL DEFAULT '',
        acceptance TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'open',
        priority TEXT NOT NULL DEFAULT 'P2',
        issue_type TEXT NOT NULL DEFAULT 'task',
        assignee TEXT,
        estimate INTEGER,
        parent_id TEXT,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        closed_at DATETIME,
        FOREIGN KEY (parent_id) REFERENCES issues(id) ON DELETE SET NULL
    );

    -- Dependencies table
    CREATE TABLE IF NOT EXISTS dependencies (
        issue_id TEXT NOT NULL,
        depends_on_id TEXT NOT NULL,
        type TEXT NOT NULL DEFAULT 'blocks',
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (issue_id, depends_on_id),
        FOREIGN KEY (issue_id) REFERENCES issues(id) ON DELETE CASCADE,
        FOREIGN KEY (depends_on_id) REFERENCES issues(id) ON DELETE CASCADE
    );

    -- Labels table
    CREATE TABLE IF NOT EXISTS labels (
        issue_id TEXT NOT NULL,
        label TEXT NOT NULL,
        PRIMARY KEY (issue_id, label),
        FOREIGN KEY (issue_id) REFERENCES issues(id) ON DELETE CASCADE
    );

    -- Comments table
    CREATE TABLE IF NOT EXISTS comments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        issue_id TEXT NOT NULL,
        author TEXT NOT NULL DEFAULT '',
        text TEXT NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (issue_id) REFERENCES issues(id) ON DELETE CASCADE
    );

    -- Events table (audit log)
    CREATE TABLE IF NOT EXISTS events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        issue_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        actor TEXT NOT NULL DEFAULT '',
        old_value TEXT,
        new_value TEXT,
        comment TEXT,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (issue_id) REFERENCES issues(id) ON DELETE CASCADE
    );

    -- Indexes
    CREATE INDEX IF NOT EXISTS idx_issues_status ON issues(status);
    CREATE INDEX IF NOT EXISTS idx_issues_priority ON issues(priority);
    CREATE INDEX IF NOT EXISTS idx_issues_assignee ON issues(assignee);
    CREATE INDEX IF NOT EXISTS idx_issues_created_at ON issues(created_at);
    CREATE INDEX IF NOT EXISTS idx_issues_parent_id ON issues(parent_id);
    CREATE INDEX IF NOT EXISTS idx_dependencies_issue ON dependencies(issue_id);
    CREATE INDEX IF NOT EXISTS idx_dependencies_depends_on ON dependencies(depends_on_id);
    CREATE INDEX IF NOT EXISTS idx_labels_label ON labels(label);
    CREATE INDEX IF NOT EXISTS idx_comments_issue ON comments(issue_id);
    CREATE INDEX IF NOT EXISTS idx_events_issue ON events(issue_id);

    -- Metadata table for schema versioning
    CREATE TABLE IF NOT EXISTS metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
    );

    -- Insert schema version
    INSERT OR REPLACE INTO metadata (key, value) VALUES ('schema_version', '#{@schema_version}');
    """

    case Sqlite3.execute(conn, schema_sql) do
      :ok -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp do_query(conn, sql, params) do
    case Sqlite3.prepare(conn, sql) do
      {:ok, statement} ->
        :ok = Sqlite3.bind(statement, params)

        case Sqlite3.columns(conn, statement) do
          {:ok, columns} ->
            case fetch_all_rows(conn, statement, columns) do
              {:ok, rows} -> {:ok, rows}
              {:error, reason} -> {:error, reason}
            end

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp fetch_all_rows(conn, statement, columns, acc \\ []) do
    case Sqlite3.step(conn, statement) do
      {:row, row} ->
        row_map = columns_to_map(columns, row)
        fetch_all_rows(conn, statement, columns, [row_map | acc])

      :done ->
        {:ok, Enum.reverse(acc)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp columns_to_map(columns, row) do
    columns
    |> Enum.zip(row)
    |> Enum.into(%{})
  end

  defp do_execute(conn, sql, params) do
    case Sqlite3.prepare(conn, sql) do
      {:ok, statement} ->
        :ok = Sqlite3.bind(statement, params)

        case Sqlite3.step(conn, statement) do
          :done ->
            case Sqlite3.changes(conn) do
              {:ok, count} -> {:ok, count}
              {:error, reason} -> {:error, reason}
            end

          {:row, _row} ->
            # INSERT with RETURNING returns a row
            {:ok, 1}

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp do_transaction(conn, statements) do
    case Sqlite3.execute(conn, "BEGIN TRANSACTION") do
      :ok ->
        results = execute_transaction_statements(conn, statements, [])

        case results do
          {:ok, values} ->
            case Sqlite3.execute(conn, "COMMIT") do
              :ok -> {:ok, Enum.reverse(values)}
              {:error, reason} -> {:error, {:commit_failed, reason}}
            end

          {:error, reason} ->
            Sqlite3.execute(conn, "ROLLBACK")
            {:error, reason}
        end

      {:error, reason} ->
        {:error, {:begin_failed, reason}}
    end
  end

  defp execute_transaction_statements(_conn, [], acc) do
    {:ok, acc}
  end

  defp execute_transaction_statements(conn, [{sql, params} | rest], acc) do
    case do_execute(conn, sql, params) do
      {:ok, result} -> execute_transaction_statements(conn, rest, [result | acc])
      {:error, reason} -> {:error, reason}
    end
  end
end
