defmodule TableauWebring do
  @moduledoc """
  A [Tableau](https://hex.pm/packages/tableau) extension for webrings.

  Declare the webrings your site belongs to and the extension resolves the
  ring navigation for you: previous, next, random and the ring home. It also
  adds RSS autodiscovery links for your site's feed and for the rings' own
  feeds, so webrings that aggregate member posts — like
  [Beambloggers](https://beambloggers.com) — can find your feed.

  ## Configuration

      config :tableau, TableauWebring,
        # Optional. Defaults to `config :tableau, :config, url: ...`.
        site: "https://example.com/",
        # Optional. When true (the default), RSS autodiscovery links are
        # rendered for the feeds of `Tableau.RSSExtension` and for each
        # webring with a :feed.
        autodiscovery: true,
        # Optional. Use these feeds instead of the `Tableau.RSSExtension` ones.
        # feeds: [%{title: "My blog", href: "/feed.xml"}],
        webrings: [
          # A hosted webring: the navigation links point at <url>/prev,
          # <url>/next and <url>/random unless you override them.
          %{
            name: "Beambloggers",
            url: "https://beambloggers.com/",
            feed: "https://beambloggers.com/feed"
          },
          # A ring with a member list: previous and next are computed around
          # your site and wrap around at the ends of the list.
          %{
            name: "Small web",
            url: "https://smallweb.example/",
            site: "https://example.com/",
            members: [
              %{name: "Ada", url: "https://ada.example/", feed: "https://ada.example/feed.xml"},
              %{name: "Grace", url: "https://grace.example/"}
            ]
          }
        ]

  The rings end up in the site token as `@site[:webrings]`, as
  `TableauWebring.Ring` structs with `name`, `slug`, `url`, `feed`, `self`,
  `members`, `previous`, `next` and `random`.

  ## RSS autodiscovery

  Put `head_links/1` inside your layout's `<head>`:

      <head>
        ...
        <%= TableauWebring.head_links(assigns) %>
      </head>

  It renders `<link rel="alternate" type="application/rss+xml">` tags for the
  feeds configured with `Tableau.RSSExtension` (or the extension `:feeds`
  config) and for the `:feed` of every configured webring.

  ## Webring options

  Each webring accepts:

  - `:name` (required) - the ring name.
  - `:slug` - short identifier, derived from `:name` by default.
  - `:url` - the ring's home page. Also the base for the default `prev`,
    `next` and `random` links.
  - `:feed` - the ring's aggregated RSS/Atom feed.
  - `:site` - your site's URL in this ring. Defaults to the extension `:site`
    or `config :tableau, :config, url: ...`.
  - `:members` - an ordered list of `%{name: ..., url: ..., feed: ...}` maps.
  - `:previous`, `:next`, `:random` - override the resolved navigation links.
  """

  use Tableau.Extension, key: :webrings, priority: 400

  alias TableauWebring.Ring

  @impl Tableau.Extension
  def config(raw_config) do
    config = Map.new(raw_config)

    webrings =
      config
      |> Map.get(:webrings, [])
      |> List.wrap()
      |> Enum.map(&normalize_ring/1)

    {:ok, Map.put(config, :webrings, webrings)}
  end

  @impl Tableau.Extension
  def pre_build(token) do
    config = get_in(token, [:extensions, :webrings, :config]) || %{}
    site_url = token.site.config.url
    default_site = resolve(Map.get(config, :site), site_url)

    rings =
      config
      |> Map.get(:webrings, [])
      |> Enum.map(&Ring.build(&1, site_url, default_site))

    feeds = feeds(config, rings, site_url)

    token =
      token
      |> put_in([:site, :webrings], rings)
      |> put_in([:site, :webring_feeds], feeds)

    {:ok, token}
  end

  @doc """
  Renders the RSS autodiscovery `<link>` tags for the site's feeds and the
  configured webring feeds.

  Pass the `assigns` of your layout:

      <%= TableauWebring.head_links(assigns) %>
  """
  def head_links(%{site: site}) when is_map(site), do: head_links(site)
  def head_links(%{webring_feeds: feeds}) when is_list(feeds), do: render_head_links(feeds)
  def head_links(_), do: ""

  defp render_head_links(feeds) do
    Enum.map_join(feeds, "\n", fn feed ->
      ~s(<link rel="alternate" type="application/rss+xml" title="#{escape(feed[:title])}" href="#{escape(feed[:href])}" />)
    end)
  end

  defp normalize_ring(raw) when is_map(raw) or is_list(raw) do
    raw = Map.new(raw)

    case raw[:name] do
      name when is_binary(name) and name != "" -> raw
      _ -> raise ArgumentError, "webring is missing a :name"
    end
  end

  defp normalize_ring(raw), do: raise(ArgumentError, "invalid webring config: #{inspect(raw)}")

  defp feeds(config, rings, site_url) do
    if Map.get(config, :autodiscovery, true) do
      site_feeds =
        case Map.get(config, :feeds) do
          feeds when is_list(feeds) -> Enum.flat_map(feeds, &normalize_feed(&1, site_url))
          _ -> rss_extension_feeds(site_url)
        end

      ring_feeds =
        for %Ring{name: name, feed: feed} <- rings, is_binary(feed) and feed != "" do
          %{title: "#{name} webring", href: feed}
        end

      site_feeds ++ ring_feeds
    else
      []
    end
  end

  defp normalize_feed(feed, site_url) when is_map(feed) or is_list(feed) do
    feed = Map.new(feed)
    href = resolve(feed[:href] || feed[:url], site_url)

    if href do
      [%{title: feed[:title] || "RSS", href: href}]
    else
      []
    end
  end

  defp normalize_feed(feed, site_url) when is_binary(feed),
    do: normalize_feed([href: feed], site_url)

  defp normalize_feed(_, _site_url), do: []

  defp rss_extension_feeds(site_url) do
    rss = Application.get_env(:tableau, Tableau.RSSExtension, %{})

    if rss[:enabled] do
      title = rss[:title] || "RSS"

      case rss[:feeds] do
        feeds when is_list(feeds) and feeds != [] ->
          for {name, feed} <- feeds, feed[:enabled] != false do
            %{title: feed[:title] || title, href: resolve("/#{name}.xml", site_url)}
          end

        _ ->
          [%{title: title, href: resolve("/feed.xml", site_url)}]
      end
    else
      []
    end
  end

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
  # dropped so config can never produce a script link.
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

  defp escape(value) do
    value
    |> to_string()
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end
end
