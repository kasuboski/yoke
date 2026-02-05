defmodule Exqlite.Sqlite3NIF do
  @moduledoc """
  This is the module where all of the NIF entry points reside. Calling this directly
  should be avoided unless you are aware of what you are doing.

  Patched to support escript execution by extracting NIF to temp directory when
  running from an archive.
  """

  @compile {:autoload, false}
  @on_load {:load_nif, 0}

  @type db() :: reference()
  @type statement() :: reference()
  @type reason() :: :atom | String.Chars.t()
  @type row() :: list()

  def load_nif() do
    # Try to detect if we're running from an escript by checking script_name
    escript_path = get_escript_path()

    path =
      if escript_path do
        # Running from escript - extract NIF
        extract_nif_to_build(escript_path)
      else
        # Regular execution - use priv_dir
        priv_dir = :code.priv_dir(:exqlite)
        :filename.join(priv_dir, ~c"sqlite3_nif")
      end

    :erlang.load_nif(path, 0)
  end

  # Get escript path if running from escript, otherwise nil
  defp get_escript_path() do
    try do
      # escript:script_name() returns the escript path when running from escript
      # but throws error when not in escript context
      script_path = :escript.script_name()

      # Verify it looks like an actual escript (has ZIP archive)
      if is_list(script_path) or is_binary(script_path) do
        path_str = to_string(script_path)
        # Only return if it's an actual escript file with ZIP data
        if File.exists?(path_str) and is_escript_archive?(path_str) do
          path_str
        else
          nil
        end
      else
        nil
      end
    catch
      _ -> nil
    end
  end

  # Check if a file is an escript archive by verifying it contains ZIP data
  defp is_escript_archive?(path) do
    case File.read(path) do
      {:ok, binary} ->
        # Check for ZIP signature (PK\x03\x04)
        # Escrips start with shebang, then have ZIP data later
        case find_zip_start(binary) do
          idx when is_integer(idx) and idx > 0 -> true
          _ -> false
        end

      _ ->
        false
    end
  end

  defp extract_nif_to_build(escript_path) do
    nif_name = "sqlite3_nif"
    nif_ext = nif_extension()

    # Use build directory instead of temp to avoid SIP issues on macOS
    build_dir =
      try do
        Mix.Project.build_path()
      rescue
        _ -> System.tmp_dir!()
      end

    nif_dir = Path.join(build_dir, "priv/exqlite")
    File.mkdir_p!(nif_dir)

    # The NIF file needs the proper extension for the OS
    # load_nif expects path without extension (it adds .so/.dll/.dylib)
    # but the file must be written WITH the extension
    file_path = Path.join(nif_dir, nif_name <> nif_ext)
    # Return path without extension for load_nif
    load_path = Path.join(nif_dir, nif_name)

    # Read escript file and extract NIF using zip
    case File.read(escript_path) do
      {:ok, escript_binary} ->
        # Find ZIP signature (PK\x03\x04) to locate start of zip data
        zip_start = find_zip_start(escript_binary)

        if zip_start > 0 do
          zip_data =
            :binary.part(escript_binary, {zip_start, byte_size(escript_binary) - zip_start})

          # Extract NIF from zip
          case :zip.extract(zip_data, [:memory]) do
            {:ok, files} ->
              expected_name = ~c"exqlite/priv/#{nif_name}.so"

              nif_data =
                Enum.find_value(files, fn
                  {file_name, data} when is_list(file_name) and is_binary(data) ->
                    if file_name == expected_name, do: data, else: nil

                  {file_name, data} when is_binary(file_name) and is_binary(data) ->
                    if to_charlist(file_name) == expected_name, do: data, else: nil

                  _ ->
                    nil
                end)

              case nif_data do
                nil ->
                  load_path

                data when byte_size(data) > 0 ->
                  File.write!(file_path, data)
                  load_path
              end

            {:error, _reason} ->
              load_path
          end
        else
          load_path
        end

      {:error, _reason} ->
        load_path
    end
  end

  # Get the NIF file extension based on OS
  defp nif_extension do
    case :os.type() do
      {:win32, _} -> ".dll"
      {:unix, :darwin} -> ".so"
      {:unix, _} -> ".so"
      _ -> ".so"
    end
  end

  # Find the start of ZIP data by looking for PK\x03\x04 signature
  defp find_zip_start(<<>>), do: -1

  defp find_zip_start(<<0x50, 0x4B, 0x03, 0x04, _rest::binary>>) do
    0
  end

  defp find_zip_start(<<_, rest::binary>>) do
    case find_zip_start(rest) do
      -1 -> -1
      n -> n + 1
    end
  end

  @spec open(String.t(), integer()) :: {:ok, db()} | {:error, reason()}
  def open(_path, _flags), do: :erlang.nif_error(:not_loaded)

  @spec close(db()) :: :ok | {:error, reason()}
  def close(_conn), do: :erlang.nif_error(:not_loaded)

  @spec interrupt(db()) :: :ok | {:error, reason()}
  def interrupt(_conn), do: :erlang.nif_error(:not_loaded)

  @spec execute(db(), String.t()) :: :ok | {:error, reason()}
  def execute(_conn, _sql), do: :erlang.nif_error(:not_loaded)

  @spec changes(db()) :: {:ok, integer()} | {:error, reason()}
  def changes(_conn), do: :erlang.nif_error(:not_loaded)

  @spec prepare(db(), String.t()) :: {:ok, statement()} | {:error, reason()}
  def prepare(_conn, _sql), do: :erlang.nif_error(:not_loaded)

  @spec step(db(), statement()) :: :done | :busy | {:row, row()} | {:error, reason()}
  def step(_conn, _statement), do: :erlang.nif_error(:not_loaded)

  @spec multi_step(db(), statement(), integer()) ::
          :busy | {:rows, [row()]} | {:done, [row()]} | {:error, reason()}
  def multi_step(_conn, _statement, _chunk_size), do: :erlang.nif_error(:not_loaded)

  @spec columns(db(), statement()) :: {:ok, list(binary())} | {:error, reason()}
  def columns(_conn, _statement), do: :erlang.nif_error(:not_loaded)

  @spec last_insert_rowid(db()) :: {:ok, integer()}
  def last_insert_rowid(_conn), do: :erlang.nif_error(:not_loaded)

  @spec transaction_status(db()) :: {:ok, :idle | :transaction}
  def transaction_status(_conn), do: :erlang.nif_error(:not_loaded)

  @spec serialize(db(), String.t()) :: {:ok, binary()} | {:error, reason()}
  def serialize(_conn, _database), do: :erlang.nif_error(:not_loaded)

  @spec deserialize(db(), String.t(), binary()) :: :ok | {:error, reason()}
  def deserialize(_conn, _database, _serialized), do: :erlang.nif_error(:not_loaded)

  @spec release(db(), statement()) :: :ok | {:error, reason()}
  def release(_conn, _statement), do: :erlang.nif_error(:not_loaded)

  @spec enable_load_extension(db(), integer()) :: :ok | {:error, reason()}
  def enable_load_extension(_conn, _flag), do: :erlang.nif_error(:not_loaded)

  @spec set_update_hook(db(), pid()) :: :ok | {:error, reason()}
  def set_update_hook(_conn, _pid), do: :erlang.nif_error(:not_loaded)

  @spec set_log_hook(pid()) :: :ok | {:error, reason()}
  def set_log_hook(_pid), do: :erlang.nif_error(:not_loaded)

  @spec bind_parameter_count(statement) :: integer
  def bind_parameter_count(_stmt), do: :erlang.nif_error(:not_loaded)

  @spec bind_parameter_index(statement, String.t()) :: integer
  def bind_parameter_index(_stmt, _name), do: :erlang.nif_error(:not_loaded)

  @spec bind_text(statement, non_neg_integer, String.t()) :: integer()
  def bind_text(_stmt, _index, _text), do: :erlang.nif_error(:not_loaded)

  @spec bind_blob(statement, non_neg_integer, binary) :: integer()
  def bind_blob(_stmt, _index, _blob), do: :erlang.nif_error(:not_loaded)

  @spec bind_integer(statement, non_neg_integer, integer) :: integer()
  def bind_integer(_stmt, _index, _integer), do: :erlang.nif_error(:not_loaded)

  @spec bind_float(statement, non_neg_integer, float) :: integer()
  def bind_float(_stmt, _index, _float), do: :erlang.nif_error(:not_loaded)

  @spec bind_null(statement, non_neg_integer) :: integer()
  def bind_null(_stmt, _index), do: :erlang.nif_error(:not_loaded)

  @spec reset(statement) :: :ok
  def reset(_stmt), do: :erlang.nif_error(:not_loaded)

  @spec errmsg(db | statement) :: String.t() | nil
  def errmsg(_db_or_stmt), do: :erlang.nif_error(:not_loaded)

  @spec errstr(integer) :: String.t()
  def errstr(_rc), do: :erlang.nif_error(:not_loaded)

  # add statement inspection tooling https://sqlite.org/c3ref/expanded_sql.html
end
