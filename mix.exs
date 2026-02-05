defmodule Yoke.MixProject do
  use Mix.Project

  def project do
    [
      app: :yoke,
      version: "0.1.0",
      elixir: ">= 1.18.0",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      elixirc_paths: elixirc_paths(Mix.env()),
      escript: escript(),
      dialyzer: dialyzer()
    ]
  end

  defp escript do
    [
      main_module: Yoke.CLI,
      name: :yoke,
      include_priv_for: [:exqlite]
    ]
  end

  defp elixirc_paths(env) do
    base = ["lib/yoke.ex", "lib/yoke", "lib/harness"]
    if env == :test, do: base ++ ["test/support"], else: base
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger],
      mod: {Yoke.Application, []}
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:dotenv, "~> 3.0"},
      {:ex_ulid, "~> 0.1.0"},
      {:exqlite, "~> 0.34"},
      {:langchain, "~> 0.5.0"},
      {:jason, "~> 1.4"},
      {:mox, "~> 1.0", only: :test}
    ]
  end

  defp dialyzer do
    [
      files: ["lib/yoke/**/*.ex", "lib/harness/**/*.ex"],
      plt_additions: [:mix],
      flags: [:unknown]
    ]
  end
end
