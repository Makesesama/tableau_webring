defmodule TableauWebring.MixProject do
  use Mix.Project

  def project do
    [
      app: :tableau_webring,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: "Webrings extension for Tableau",
      docs: [main: "TableauWebring", extras: ["README.md"]]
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
end
