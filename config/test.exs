import Config

# Test-specific configuration
# This file is loaded before the application starts in test environment

# Use in-memory database for tests
config :yoke, :db_path, ":memory:"
