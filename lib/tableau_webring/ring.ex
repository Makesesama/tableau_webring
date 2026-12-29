defmodule TableauWebring.Ring do
  @moduledoc """
  A webring with its navigation links resolved for this site.

  - `:name` - the webring's name.
  - `:slug` - a short identifier, derived from the name unless configured.
  - `:url` - the webring's home page (its hub), if any.
  - `:feed` - the webring's aggregated RSS/Atom feed, if any.
  - `:self` - this site's URL in the ring.
  - `:members` - the ring's members as `TableauWebring.Member` structs.
  - `:previous`, `:next`, `:random` - navigation URLs, or `nil` when the ring
    doesn't provide one.
  """

  alias TableauWebring.Member

  @type t :: %__MODULE__{
          name: String.t(),
          slug: String.t(),
          url: String.t() | nil,
          feed: String.t() | nil,
          self: String.t() | nil,
          members: [Member.t()],
          previous: String.t() | nil,
          next: String.t() | nil,
          random: String.t() | nil
        }

  defstruct [:name, :slug, :url, :feed, :self, :previous, :next, :random, members: []]

  @doc false
  def build(raw, site_url, default_site \\ nil)

  def build(raw, site_url, default_site) when is_map(raw) do
    name = raw |> Map.fetch!(:name) |> to_string()
    url = resolve(raw[:url], site_url)
    self_url = resolve(raw[:site], site_url) || default_site || site_url
    members = build_members(Map.get(raw, :members, []), self_url, url || site_url)

    {members_previous, members_next} = neighbour_links(members)
    base = url || site_url

    %__MODULE__{
      name: name,
      slug: slugify(raw[:slug] || name),
      url: url,
      feed: resolve(raw[:feed], url || site_url),
      self: self_url,
      members: members,
      previous: resolve(raw[:previous], base) || members_previous || hub_link(url, "prev"),
      next: resolve(raw[:next], base) || members_next || hub_link(url, "next"),
      random: resolve(raw[:random], base) || hub_link(url, "random")
    }
  end

  def build(raw, _site_url, _default_site) do
    raise ArgumentError, "invalid webring config: #{inspect(raw)}"
  end

  # Previous and next come from the member list when it can be found, wrapping
  # around at both ends of the ring.
  defp neighbour_links(members) do
    case Enum.find_index(members, & &1.current) do
      nil ->
        {nil, nil}

      index ->
        count = length(members)
        previous = Enum.at(members, rem(index - 1 + count, count))
        next = Enum.at(members, rem(index + 1, count))
        {previous && previous.url, next && next.url}
    end
  end

  defp build_members(members, self_url, base) when is_list(members) do
    Enum.map(members, fn raw ->
      raw = to_map!(raw, "member")
      url = resolve(raw[:url], base)

      %Member{
        name: raw[:name] && to_string(raw[:name]),
        url: url,
        feed: resolve(raw[:feed], url || base),
        current: same_url?(url, self_url)
      }
    end)
  end

  defp build_members(other, _self_url, _base) do
    raise ArgumentError, "invalid webring members: #{inspect(other)}"
  end

  defp hub_link(nil, _path), do: nil
  defp hub_link(url, path), do: resolve(path, url)

  defp resolve(nil, _base), do: nil
  defp resolve("", _base), do: nil

  defp resolve(value, base) do
    uri = URI.parse(value)

    resolved =
      cond do
        uri.scheme ->
          value

        is_binary(base) and base != "" ->
          base |> ensure_directory() |> URI.merge(value) |> URI.to_string()

        true ->
          value
      end

    safe_url(resolved)
  end

  # Only http(s) links are kept; anything else (javascript:, data:, ...) is
  # dropped so ring data can never become a script link.
  defp safe_url(url) do
    uri = URI.parse(url)
    scheme = uri.scheme && String.downcase(uri.scheme)

    if scheme in ["http", "https"], do: url, else: nil
  end

  defp ensure_directory(url) do
    uri = URI.parse(url)
    path = uri.path || ""

    if String.ends_with?(path, "/") do
      url
    else
      URI.to_string(%{uri | path: path <> "/"})
    end
  end

  defp same_url?(a, b) do
    a = normalize_url(a)
    a != nil and a == normalize_url(b)
  end

  defp normalize_url(url) when is_binary(url) do
    uri = URI.parse(url)

    host =
      uri.host
      |> to_string()
      |> String.downcase()
      |> String.replace_prefix("www.", "")

    path = (uri.path || "") |> String.trim_trailing("/")
    {host, path}
  end

  defp normalize_url(_), do: nil

  defp slugify(value) do
    slug =
      value
      |> to_string()
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9]+/, "-")
      |> String.trim("-")

    if slug == "", do: "webring", else: slug
  end

  defp to_map!(value, _what) when is_map(value), do: value
  defp to_map!(value, _what) when is_list(value), do: Map.new(value)

  defp to_map!(value, what) do
    raise ArgumentError, "invalid webring #{what}: #{inspect(value)}"
  end
end
