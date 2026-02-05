defmodule Yoke.LLMProviders do
  @moduledoc """
  LLM provider configurations for the Yoke harness.

  Each provider defines its module, model, API endpoint, and authentication.

  **IMPORTANT**: All configuration values are read from Application config,
  which is populated by `Yoke.Config.load_from_env!/0` at startup.
  Do NOT use System.get_env directly in this module.
  """

  @doc """
  Returns the configuration for all available LLM providers.

  Values are read from Application config, which is populated at startup
  by loading environment variables from .env file and system environment.
  """
  def all do
    %{
      openai: %{
        module: LangChain.ChatModels.ChatOpenAI,
        endpoint: Application.get_env(:yoke, :openai_api_base),
        api_key: Application.get_env(:yoke, :openai_api_key),
        model: Application.get_env(:yoke, :openai_model, "gpt-4"),
        temperature: Application.get_env(:yoke, :openai_temperature, 0.7)
      },
      local: %{
        module: LangChain.ChatModels.ChatOpenAI,
        endpoint: Application.get_env(:yoke, :local_llm_endpoint, "http://localhost:11434/v1"),
        api_key: Application.get_env(:yoke, :local_llm_api_key, "not-needed"),
        model: Application.get_env(:yoke, :local_llm_model, "llama2"),
        temperature: Application.get_env(:yoke, :local_llm_temperature, 0.7)
      },
      anthropic: %{
        module: LangChain.ChatModels.ChatAnthropic,
        api_key: Application.get_env(:yoke, :anthropic_api_key),
        model: Application.get_env(:yoke, :anthropic_model, "claude-3-sonnet-20240229"),
        temperature: Application.get_env(:yoke, :anthropic_temperature, 0.7)
      },
      grok: %{
        module: LangChain.ChatModels.ChatGrok,
        api_key: Application.get_env(:yoke, :grok_api_key),
        model: Application.get_env(:yoke, :grok_model, "grok-2"),
        temperature: Application.get_env(:yoke, :grok_temperature, 0.7)
      }
    }
  end

  @doc """
  Returns the configuration for a specific provider.
  """
  def get(provider_name) when is_atom(provider_name) do
    case Map.get(all(), provider_name) do
      nil ->
        available = Map.keys(all()) |> Enum.join(", ")
        raise "Unknown LLM provider: #{provider_name}. Available: #{available}"

      config ->
        config
    end
  end

  @doc """
  Returns the currently active provider based on Application config.
  """
  def active do
    provider = Application.get_env(:yoke, :active_llm_provider, :openai)

    get(provider)
  end
end
