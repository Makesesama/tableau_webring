defmodule TableauWebring.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/Makesesama/tableau_webring"

  def project do
    [
      app: :tableau_webring,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: "Webrings extension for Tableau",
      package: package(),
      source_url: @source_url,
      docs: [
        main: "TableauWebring",
        extras: ["README.md"],
        source_ref: "v#{@version}",
        source_url: @source_url
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:tableau, "~> 0.31"},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files: ~w(lib mix.exs README.md LICENSE)
    ]
  end
end
