defmodule Yoke.Tasks.Repo do
  @moduledoc """
  Repository module for task tracker database operations.

  Provides CRUD operations for issues, dependencies, labels, comments, and events.
  Uses the Database GenServer for connection management.

  ## Usage

      # Create an issue
      {:ok, issue} = Yoke.Tasks.Repo.create_issue(%{
        title: "Implement feature",
        description: "Add new feature X"
      })

      # Get ready issues
      {:ok, issues} = Yoke.Tasks.Repo.list_ready()

      # Update status
      {:ok, updated} = Yoke.Tasks.Repo.update_status(issue.id, "in_progress")

  """

  alias Yoke.Tasks.{Database, Issue, Dependency, Label, Comment, Event}

  @doc """
  Lists all issues.

  ## Examples

      iex> Yoke.Tasks.Repo.list_issues()
      {:ok, [%Yoke.Tasks.Issue{}, ...]}

  """
  @spec list_issues() :: {:ok, list(Issue.t())} | {:error, term()}
  def list_issues do
    sql = """
    SELECT * FROM issues
    ORDER BY created_at DESC
    """

    case Database.query(sql, []) do
      {:ok, rows} -> {:ok, Enum.map(rows, &Issue.from_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Lists all ready (unblocked) issues.

  A task is "ready" when:
  - Status is "open"
  - No blocking dependencies exist (dependencies where type='blocks' and status is not 'closed')

  ## Examples

      iex> Yoke.Tasks.Repo.list_ready()
      {:ok, [%Yoke.Tasks.Issue{}, ...]}

  """
  @spec list_ready() :: {:ok, list(Issue.t())} | {:error, term()}
  def list_ready do
    # Recursive CTE to find blocked issues and their children
    sql = """
    WITH RECURSIVE
      -- Find issues blocked directly by dependencies
      blocked_directly AS (
        SELECT DISTINCT d.issue_id
        FROM dependencies d
        JOIN issues blocker ON d.depends_on_id = blocker.id
        WHERE d.type = 'blocks'
          AND blocker.status IN ('open', 'in_progress', 'blocked')
      ),
      -- Propagate blockage to all descendants via parent-child
      blocked_transitively AS (
        -- Base case: directly blocked issues
        SELECT issue_id, 0 as depth
        FROM blocked_directly
        UNION ALL
        -- Recursive case: children of blocked issues inherit blockage
        SELECT d.issue_id, bt.depth + 1
        FROM blocked_transitively bt
        JOIN dependencies d ON d.depends_on_id = bt.issue_id
        WHERE d.type = 'parent-child'
          AND bt.depth < 50
      )
    SELECT i.*
    FROM issues i
    WHERE i.status = 'open'
      AND NOT EXISTS (
        SELECT 1 FROM blocked_transitively WHERE issue_id = i.id
      )
    ORDER BY i.priority ASC, i.created_at ASC
    """

    case Database.query(sql, []) do
      {:ok, rows} ->
        issues = Enum.map(rows, &Issue.from_map/1)

        # Load labels for each issue
        issues_with_labels =
          Enum.map(issues, fn issue ->
            {:ok, labels} = get_labels(issue.id)
            Map.put(issue, :labels, Enum.map(labels, & &1.label))
          end)

        {:ok, issues_with_labels}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Gets a single issue by ID with all related data.

  Returns the issue with labels, dependencies, and comments populated.

  ## Examples

      iex> Yoke.Tasks.Repo.get_issue("task-123")
      {:ok, %Yoke.Tasks.Issue{}}

      iex> Yoke.Tasks.Repo.get_issue("nonexistent")
      {:error, :not_found}

  """
  @spec get_issue(String.t()) :: {:ok, Issue.t()} | {:error, :not_found | term()}
  def get_issue(id) do
    sql = "SELECT * FROM issues WHERE id = ?"

    case Database.query(sql, [id]) do
      {:ok, [row]} ->
        issue = Issue.from_map(row)
        # Load related data
        {:ok, labels} = get_labels(id)
        {:ok, dependencies} = get_dependencies(id)
        {:ok, comments} = get_comments(id)
        {:ok, events} = get_events(id)

        issue =
          Map.merge(issue, %{
            labels: Enum.map(labels, & &1.label),
            dependencies: dependencies,
            comments: comments,
            events: events
          })

        {:ok, issue}

      {:ok, []} ->
        {:error, :not_found}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Creates a new issue with optional dependencies and labels.

  ## Options

  - `:labels` - List of label strings to add
  - `:dependencies` - List of %{depends_on_id: "id", type: "blocks"} maps

  ## Examples

      iex> Yoke.Tasks.Repo.create_issue(%{title: "Task", description: "Desc"})
      {:ok, %Yoke.Tasks.Issue{}}

      iex> Yoke.Tasks.Repo.create_issue(%{title: "Task"}, labels: ["bug"])
      {:ok, %Yoke.Tasks.Issue{}}

  """
  @spec create_issue(map(), keyword()) :: {:ok, Issue.t()} | {:error, term()}
  def create_issue(attrs, opts \\ []) do
    id = generate_id(attrs[:issue_type] || attrs["issue_type"] || "task")

    issue = %Issue{
      id: id,
      title: attrs[:title] || attrs["title"] || "",
      description: attrs[:description] || attrs["description"] || "",
      design: attrs[:design] || attrs["design"] || "",
      acceptance: attrs[:acceptance] || attrs["acceptance"] || "",
      notes: attrs[:notes] || attrs["notes"] || "",
      status: "open",
      priority: attrs[:priority] || attrs["priority"] || "P2",
      issue_type: attrs[:issue_type] || attrs["issue_type"] || "task",
      assignee: attrs[:assignee] || attrs["assignee"],
      estimate: attrs[:estimate] || attrs["estimate"],
      parent_id: attrs[:parent_id] || attrs["parent_id"]
    }

    labels = opts[:labels] || []
    dependencies = opts[:dependencies] || []

    # Validate before inserting
    case Issue.validate(issue) do
      :ok ->
        insert_issue_with_related(issue, labels, dependencies)

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Updates an issue's status.

  Also logs an event for the status change.

  ## Examples

      iex> Yoke.Tasks.Repo.update_status("task-123", "in_progress")
      {:ok, %Yoke.Tasks.Issue{status: "in_progress"}}

  """
  @spec update_status(String.t(), String.t(), String.t()) :: {:ok, Issue.t()} | {:error, term()}
  def update_status(id, new_status, actor \\ "yoke") do
    # Get current status first
    case get_issue(id) do
      {:ok, issue} ->
        closed_at = if new_status == "closed", do: current_timestamp(), else: issue.closed_at

        sql = """
        UPDATE issues
        SET status = ?, updated_at = ?, closed_at = ?
        WHERE id = ?
        """

        case Database.execute(sql, [new_status, current_timestamp(), closed_at, id]) do
          {:ok, 1} ->
            # Log the event
            event = Event.status_change(id, issue.status, new_status, actor)
            log_event(event)

            get_issue(id)

          {:ok, 0} ->
            {:error, :not_found}

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Closes an issue.

  Shortcut for update_status(id, "closed").

  ## Examples

      iex> Yoke.Tasks.Repo.close_issue("task-123")
      {:ok, %Yoke.Tasks.Issue{status: "closed"}}

  """
  @spec close_issue(String.t(), String.t()) :: {:ok, Issue.t()} | {:error, term()}
  def close_issue(id, actor \\ "yoke") do
    update_status(id, "closed", actor)
  end

  @doc """
  Adds labels to an issue.

  ## Examples

      iex> Yoke.Tasks.Repo.add_labels("task-123", ["bug", "urgent"])
      {:ok, 2}

  """
  @spec add_labels(String.t(), list(String.t()), String.t()) ::
          {:ok, integer()} | {:error, term()}
  def add_labels(id, labels, actor \\ "yoke") when is_list(labels) do
    statements =
      Enum.map(labels, fn label ->
        {
          "INSERT OR IGNORE INTO labels (issue_id, label) VALUES (?, ?)",
          [id, label]
        }
      end)

    case Database.transaction(statements) do
      {:ok, results} ->
        # Log events for each label added
        Enum.each(labels, fn label ->
          event = Event.label_added(id, label, actor)
          log_event(event)
        end)

        count = Enum.count(results, &(&1 == 1))
        {:ok, count}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Gets labels for an issue.

  ## Examples

      iex> Yoke.Tasks.Repo.get_labels("task-123")
      {:ok, [%Yoke.Tasks.Label{}, ...]}

  """
  @spec get_labels(String.t()) :: {:ok, list(Label.t())} | {:error, term()}
  def get_labels(issue_id) do
    sql = "SELECT * FROM labels WHERE issue_id = ? ORDER BY label"

    case Database.query(sql, [issue_id]) do
      {:ok, rows} -> {:ok, Enum.map(rows, &Label.from_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Gets dependencies for an issue (what this issue depends on).

  ## Examples

      iex> Yoke.Tasks.Repo.get_dependencies("task-123")
      {:ok, [%Yoke.Tasks.Dependency{}, ...]}

  """
  @spec get_dependencies(String.t()) :: {:ok, list(Dependency.t())} | {:error, term()}
  def get_dependencies(issue_id) do
    sql = "SELECT * FROM dependencies WHERE issue_id = ?"

    case Database.query(sql, [issue_id]) do
      {:ok, rows} -> {:ok, Enum.map(rows, &Dependency.from_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Gets dependents for an issue (what depends on this issue).

  ## Examples

      iex> Yoke.Tasks.Repo.get_dependents("task-123")
      {:ok, [%Yoke.Tasks.Dependency{}, ...]}

  """
  @spec get_dependents(String.t()) :: {:ok, list(Dependency.t())} | {:error, term()}
  def get_dependents(depends_on_id) do
    sql = "SELECT * FROM dependencies WHERE depends_on_id = ?"

    case Database.query(sql, [depends_on_id]) do
      {:ok, rows} -> {:ok, Enum.map(rows, &Dependency.from_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Creates a dependency between two issues.

  ## Examples

      iex> Yoke.Tasks.Repo.create_dependency("task-2", "task-1", "blocks")
      {:ok, %Yoke.Tasks.Dependency{}}

  """
  @spec create_dependency(String.t(), String.t(), String.t()) ::
          {:ok, Dependency.t()} | {:error, term()}
  def create_dependency(issue_id, depends_on_id, type \\ "blocks") do
    dep = %Dependency{
      issue_id: issue_id,
      depends_on_id: depends_on_id,
      type: type
    }

    case Dependency.validate(dep) do
      :ok ->
        sql = """
        INSERT INTO dependencies (issue_id, depends_on_id, type)
        VALUES (?, ?, ?)
        """

        case Database.execute(sql, [issue_id, depends_on_id, type]) do
          {:ok, _count} -> {:ok, dep}
          {:error, reason} -> {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Gets comments for an issue.

  ## Examples

      iex> Yoke.Tasks.Repo.get_comments("task-123")
      {:ok, [%Yoke.Tasks.Comment{}, ...]}

  """
  @spec get_comments(String.t()) :: {:ok, list(Comment.t())} | {:error, term()}
  def get_comments(issue_id) do
    sql = "SELECT * FROM comments WHERE issue_id = ? ORDER BY created_at DESC"

    case Database.query(sql, [issue_id]) do
      {:ok, rows} -> {:ok, Enum.map(rows, &Comment.from_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Creates a comment on an issue.

  ## Examples

      iex> Yoke.Tasks.Repo.create_comment("task-123", "Looking good", "dev")
      {:ok, %Yoke.Tasks.Comment{}}

  """
  @spec create_comment(String.t(), String.t(), String.t()) ::
          {:ok, Comment.t()} | {:error, term()}
  def create_comment(issue_id, text, author \\ "") do
    comment = %Comment{
      issue_id: issue_id,
      text: text,
      author: author
    }

    case Comment.validate(comment) do
      :ok ->
        sql = """
        INSERT INTO comments (issue_id, author, text)
        VALUES (?, ?, ?)
        """

        case Database.execute(sql, [issue_id, author, text]) do
          {:ok, _count} ->
            # Get the created comment with its ID
            {:ok, comments} = get_comments(issue_id)
            {:ok, List.first(comments)}

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Gets events (audit log) for an issue.

  ## Examples

      iex> Yoke.Tasks.Repo.get_events("task-123")
      {:ok, [%Yoke.Tasks.Event{}, ...]}

  """
  @spec get_events(String.t()) :: {:ok, list(Event.t())} | {:error, term()}
  def get_events(issue_id) do
    sql = "SELECT * FROM events WHERE issue_id = ? ORDER BY created_at DESC"

    case Database.query(sql, [issue_id]) do
      {:ok, rows} -> {:ok, Enum.map(rows, &Event.from_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Logs an event to the audit log.

  ## Examples

      iex> Yoke.Tasks.Repo.log_event(%Yoke.Tasks.Event{issue_id: "task-1", event_type: "created"})
      {:ok, %Yoke.Tasks.Event{}}

  """
  @spec log_event(Event.t()) :: {:ok, Event.t()} | {:error, term()}
  def log_event(%Event{} = event) do
    case Event.validate(event) do
      :ok ->
        map = Event.to_db_map(event)

        sql = """
        INSERT INTO events (issue_id, event_type, actor, old_value, new_value, comment)
        VALUES (?, ?, ?, ?, ?, ?)
        """

        params = [
          map.issue_id,
          map.event_type,
          map.actor,
          map.old_value,
          map.new_value,
          map.comment
        ]

        case Database.execute(sql, params) do
          {:ok, _count} -> {:ok, event}
          {:error, reason} -> {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Counts the number of epics in the database.

  ## Examples

      iex> Yoke.Tasks.Repo.count_epics()
      {:ok, 3}

  """
  @spec count_epics() :: {:ok, integer()} | {:error, term()}
  def count_epics do
    sql = "SELECT COUNT(*) as count FROM issues WHERE issue_type = 'epic' AND status != 'closed'"

    case Database.query(sql, []) do
      {:ok, [%{"count" => count}]} -> {:ok, count}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Gets child issues (issues where parent_id = id).

  ## Examples

      iex> Yoke.Tasks.Repo.get_children("epic-123")
      {:ok, [%Yoke.Tasks.Issue{}, ...]}

  """
  @spec get_children(String.t()) :: {:ok, list(Issue.t())} | {:error, term()}
  def get_children(parent_id) do
    sql = "SELECT * FROM issues WHERE parent_id = ? ORDER BY created_at"

    case Database.query(sql, [parent_id]) do
      {:ok, rows} -> {:ok, Enum.map(rows, &Issue.from_map/1)}
      {:error, reason} -> {:error, reason}
    end
  end

  # Private Functions

  defp insert_issue_with_related(issue, labels, dependencies) do
    issue_sql = """
    INSERT INTO issues (
      id, title, description, design, acceptance, notes,
      status, priority, issue_type, assignee, estimate, parent_id
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """

    issue_params = [
      issue.id,
      issue.title,
      issue.description,
      issue.design,
      issue.acceptance,
      issue.notes,
      issue.status,
      issue.priority,
      issue.issue_type,
      issue.assignee,
      issue.estimate,
      issue.parent_id
    ]

    # Build transaction statements
    statements = [{issue_sql, issue_params}]

    # Add label statements
    label_statements =
      Enum.map(labels, fn label ->
        {"INSERT INTO labels (issue_id, label) VALUES (?, ?)", [issue.id, label]}
      end)

    # Add dependency statements
    dep_statements =
      Enum.map(dependencies, fn dep ->
        type = dep[:type] || "blocks"

        {"INSERT INTO dependencies (issue_id, depends_on_id, type) VALUES (?, ?, ?)",
         [issue.id, dep.depends_on_id, type]}
      end)

    all_statements = statements ++ label_statements ++ dep_statements

    case Database.transaction(all_statements) do
      {:ok, _results} ->
        # Log creation event
        event = Event.created(issue.id)
        log_event(event)

        # Return the created issue with labels and dependencies populated
        issue_with_related = %{issue | labels: labels}
        {:ok, issue_with_related}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp generate_id(type) do
    ulid = ExULID.ULID.generate()
    "#{type}-#{ulid}"
  end

  defp current_timestamp do
    DateTime.utc_now() |> DateTime.to_iso8601()
  end
end
