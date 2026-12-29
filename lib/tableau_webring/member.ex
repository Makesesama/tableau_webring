defmodule TableauWebring.Member do
  @moduledoc """
  A site in a webring.

  - `:name` - the site's display name.
  - `:url` - the site's URL.
  - `:feed` - the site's RSS/Atom feed, when it has one.
  - `:current` - `true` for the site this build belongs to.
  """

  @type t :: %__MODULE__{
          name: String.t() | nil,
          url: String.t() | nil,
          feed: String.t() | nil,
          current: boolean()
        }

  defstruct [:name, :url, :feed, current: false]
end
