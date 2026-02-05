# Agent Guidelines

## Development Guidelines
* You must ensure code is formatted !mix format
* You must ensure code passes dialyzer !mix dialyzer
* Make extensive use of module docs including doctests
* Use mise for development tools `mise activate`

## Common Pitfalls

### Configuration Strategy

**Core Principle: Application config is the single source of truth**

We use `Application.get_env/3` exclusively for runtime configuration. Environment variables are loaded via `Dotenv.load!/0` and set as Application config. This ensures:

- Secrets stay out of the compiled binary
- Single source of truth for all configuration
- Consistent behavior across Mix, escripts, and releases
- Easy testing with Application.put_env

#### Escript-Specific Behavior

For escripts, `runtime.exs` is evaluated at BUILD time, not runtime. The escript entry point must call `Yoke.Config.load_from_env!/0` to load dotenv and populate Application config before any other code runs.

#### Anti-Patterns (Never Do This)

```elixir
# BAD - Direct System.get_env bypasses runtime.exs and Application config
api_key = System.get_env("OPENAI_API_KEY")

# BAD - Module attribute evaluated at compile time (bakes secrets into binary)
@api_key System.get_env("OPENAI_API_KEY")

# BAD - Mix.env() not available in escripts at runtime
if Mix.env() == :test do
  # This crashes in escripts!
end
```

#### Correct Patterns

```elixir
# GOOD - Use Application.get_env with defaults
api_key = Application.get_env(:yoke, :openai_api_key)
temperature = Application.get_env(:yoke, :llm_temperature, 0.7)

# GOOD - Compile-time check using module attribute for environment
@test_mode Mix.env() == :test

if @test_mode do
  # Works in both Mix and escripts
end

# GOOD - Loading config at escript startup (in main/1)
def main(_args) do
  Yoke.Config.load_from_env!()
  # ... rest of application
end
```

### Resource Cleanup
When using Agents, processes, or other resources that require cleanup, wrap operations in `try/after` blocks to ensure cleanup happens even if exceptions occur.

```elixir
# BAD - resource leak if exception occurs
{:ok, agent} = Agent.start_link(fn -> %{} end)
result = do_work(agent)  # If this crashes, agent is never stopped
Agent.stop(agent)

# GOOD - cleanup guaranteed
{:ok, agent} = Agent.start_link(fn -> %{} end)
try do
  do_work(agent)
after
  Agent.stop(agent)
end
```

## Elixir Core Usage Rules

### Pattern Matching
- Use pattern matching over conditional logic when possible
- Prefer to match on function heads instead of using `if`/`else` or `case` in function bodies

### Error Handling
- Use `{:ok, result}` and `{:error, reason}` tuples for operations that can fail
- Avoid raising exceptions for control flow
- Use `with` for chaining operations that return `{:ok, _}` or `{:error, _}`

### Common Mistakes to Avoid
- Elixir has no `return` statement, nor early returns. The last expression in a block is always returned.
- Don't use `Enum` functions on large collections when `Stream` is more appropriate
- Avoid nested `case` statements - refactor to a single `case`, `with` or separate functions
- Don't use `String.to_atom/1` on user input (memory leak risk)
- Lists and enumerables cannot be indexed with brackets. Use pattern matching or `Enum` functions
- Prefer `Enum` functions like `Enum.reduce` over recursion
- When recursion is necessary, prefer to use pattern matching in function heads for base case detection
- Using the process dictionary is typically a sign of unidiomatic code
- Only use macros if explicitly requested
- There are many useful standard library functions, prefer to use them where possible

### Function Design
- Use guard clauses: `when is_binary(name) and byte_size(name) > 0`
- Prefer multiple function clauses over complex conditional logic
- Name functions descriptively: `calculate_total_price/2` not `calc/2`
- Predicate function names should not start with `is` and should end in a question mark. 
- Names like `is_thing` should be reserved for guards

### Data Structures
- Use structs over maps when the shape is known: `defstruct [:name, :age]`
- Prefer keyword lists for options: `[timeout: 5000, retries: 3]`
- Use maps for dynamic key-value data
- Prefer to prepend to lists `[new | list]` not `list ++ [new]`

### Mix Tasks

- Use `mix help` to list available mix tasks
- Use `mix help task_name` to get docs for an individual task
- Read the docs and options fully before using tasks

### Testing
- Run tests in a specific file with `mix test test/my_test.exs` and a specific test 
  with the line number `mix test path/to/test.exs:123`
- Limit the number of failed tests with `mix test --max-failures n`
- Use `@tag` to tag specific tests, and `mix test --only tag` to run only those tests
- Use `assert_raise` for testing expected exceptions: `assert_raise ArgumentError, fn -> invalid_function() end`

<!-- opensrc:start -->

## Source Code Reference

Source code for dependencies is available in `opensrc/` for deeper understanding of implementation details.

See `opensrc/sources.json` for the list of available packages and their versions.

Use this source code when you need to understand how a package works internally, not just its types/interface.

### Fetching Additional Source Code

To fetch source code for a package or repository you need to understand, run:

```bash
bunx opensrc <package>           # npm package (e.g., npx opensrc zod)
bunx opensrc pypi:<package>      # Python package (e.g., npx opensrc pypi:requests)
bunx opensrc crates:<package>    # Rust crate (e.g., npx opensrc crates:serde)
bunx opensrc <owner>/<repo>      # GitHub repo (e.g., npx opensrc vercel/ai)
```

<!-- opensrc:end -->
