import Config

# Load environment variables from .env file
# This runs before application start, so it works with --no-start flag
# NOTE: For escripts, this runs at BUILD time, not runtime.
# For escripts, Yoke.Config.load_from_env!/0 is called at startup instead.
Dotenv.load!()

# ============================================
# LLM Provider Configuration
# ============================================

# Which provider to use: openai, local, anthropic, grok
# Provider configs are defined in lib/yoke/llm_providers.ex
config :yoke,
       :active_llm_provider,
       System.get_env("YOKE_LLM_PROVIDER", "openai") |> String.to_atom()

# Global LangChain API keys (used as fallback if per-provider key not set)
config :langchain, :openai_key, System.fetch_env("OPENAI_API_KEY")
config :langchain, :openai_org_id, System.fetch_env("OPENAI_ORG_ID")
config :langchain, :anthropic_key, System.fetch_env("ANTHROPIC_API_KEY")
config :langchain, :grok_key, System.fetch_env("GROK_API_KEY")

# Endpoint configuration for providers
config :yoke, :openai_api_base, System.get_env("OPENAI_API_BASE")

config :yoke,
       :local_llm_endpoint,
       System.get_env("LOCAL_LLM_ENDPOINT", "http://localhost:11434/v1")

# Global settings
config :yoke, :llm_temperature, System.get_env("YOKE_LLM_TEMPERATURE", "0.7")
config :yoke, :planner_verbose, System.get_env("YOKE_PLANNER_VERBOSE", "false") == "true"
