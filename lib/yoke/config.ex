defmodule Yoke.Config do
  @moduledoc """
  Configuration management for Yoke.

  Handles loading environment variables and populating Application config.
  This is the single source of truth for all runtime configuration.

  Must be called at application startup (especially for escripts) before
  any other code that depends on configuration values.

  ## Escript Behavior

  For escripts, `runtime.exs` is evaluated at BUILD time, not runtime.
  This module must be explicitly called in the escript's `main/1` function
  to load the .env file and populate Application config.

  ## Usage

      def main(_args) do
        Yoke.Config.load_from_env!()
        # ... rest of application
      end

  ## Configuration Hierarchy

  Values are loaded in this priority order:
  1. System environment variables (highest priority)
  2. .env file values
  3. Default values (lowest priority)

  All values are stored in Application config for consistent access.
  """

  @doc """
  Loads environment variables from .env file and system environment,
  then populates Application config.

  This function should be called as early as possible in the application
  lifecycle, especially for escripts where runtime.exs is not re-evaluated.

  ## Examples

      iex> Yoke.Config.load_from_env!()
      :ok

  """
  @spec load_from_env!() :: :ok
  def load_from_env!() do
    # Load .env file first (lowest priority)
    Dotenv.load!()

    # Now load all config into Application env
    # This ensures System.get_env reads both .env and actual env vars
    load_core_config()
    load_llm_config()
    load_planner_config()

    :ok
  end

  defp load_core_config do
    # Core application settings
    Application.put_env(
      :yoke,
      :active_llm_provider,
      System.get_env("YOKE_LLM_PROVIDER", "openai") |> String.to_atom()
    )

    # Database path - supports :memory: for dev/test, file path for prod
    Application.put_env(
      :yoke,
      :db_path,
      System.get_env("YOKE_DB_PATH", ".yoke/tasks.db")
    )
  end

  defp load_llm_config do
    # OpenAI configuration
    Application.put_env(:yoke, :openai_api_key, System.get_env("OPENAI_API_KEY"))
    Application.put_env(:yoke, :openai_api_base, System.get_env("OPENAI_API_BASE"))
    Application.put_env(:yoke, :openai_model, System.get_env("OPENAI_MODEL", "gpt-4"))
    Application.put_env(:yoke, :openai_org_id, System.get_env("OPENAI_ORG_ID"))

    Application.put_env(
      :yoke,
      :openai_temperature,
      parse_float(System.get_env("OPENAI_TEMPERATURE", "0.7"))
    )

    # Anthropic configuration
    Application.put_env(:yoke, :anthropic_api_key, System.get_env("ANTHROPIC_API_KEY"))

    Application.put_env(
      :yoke,
      :anthropic_model,
      System.get_env("ANTHROPIC_MODEL", "claude-3-sonnet-20240229")
    )

    Application.put_env(
      :yoke,
      :anthropic_temperature,
      parse_float(System.get_env("ANTHROPIC_TEMPERATURE", "0.7"))
    )

    # Grok configuration
    Application.put_env(:yoke, :grok_api_key, System.get_env("GROK_API_KEY"))
    Application.put_env(:yoke, :grok_model, System.get_env("XAI_MODEL", "grok-2"))

    Application.put_env(
      :yoke,
      :grok_temperature,
      parse_float(System.get_env("XAI_TEMPERATURE", "0.7"))
    )

    # Local LLM configuration
    Application.put_env(
      :yoke,
      :local_llm_endpoint,
      System.get_env("LOCAL_LLM_ENDPOINT", "http://localhost:11434/v1")
    )

    Application.put_env(
      :yoke,
      :local_llm_api_key,
      System.get_env("LOCAL_LLM_API_KEY", "not-needed")
    )

    Application.put_env(:yoke, :local_llm_model, System.get_env("LOCAL_LLM_MODEL", "llama2"))

    Application.put_env(
      :yoke,
      :local_llm_temperature,
      parse_float(System.get_env("LOCAL_LLM_TEMPERATURE", "0.7"))
    )

    # Global LangChain API keys (fallback for providers)
    # These are used by LangChain itself, not our code
    Application.put_env(:langchain, :openai_key, System.get_env("OPENAI_API_KEY"))
    Application.put_env(:langchain, :openai_org_id, System.get_env("OPENAI_ORG_ID"))
    Application.put_env(:langchain, :anthropic_key, System.get_env("ANTHROPIC_API_KEY"))
    Application.put_env(:langchain, :grok_key, System.get_env("GROK_API_KEY"))
  end

  defp load_planner_config do
    Application.put_env(
      :yoke,
      :planner_verbose,
      System.get_env("YOKE_PLANNER_VERBOSE", "false") == "true"
    )

    Application.put_env(
      :yoke,
      :llm_temperature,
      parse_float(System.get_env("YOKE_LLM_TEMPERATURE", "0.7"))
    )
  end

  defp parse_float(value) when is_binary(value) do
    case Float.parse(value) do
      {num, _} -> num
      :error -> 0.7
    end
  end
end
