# TableauWebring

A [Tableau](https://hex.pm/packages/tableau) extension for webrings.

Declare the webrings your site belongs to and the extension resolves the ring
navigation for you: previous, next, random and the ring home. It also adds RSS
autodiscovery links for your site's feed and for the rings' own feeds, so
webrings that aggregate member posts — like
[Beambloggers](https://beambloggers.com) — can find your feed.

## Installation

Add `tableau_webring` to your dependencies:

```elixir
def deps do
  [
    {:tableau, "~> 0.31"},
    {:tableau_webring, "~> 0.1"}
  ]
end
```

## Configuration

```elixir
# config/config.exs
config :tableau, TableauWebring,
  # Optional. Defaults to `config :tableau, :config, url: ...`.
  site: "https://example.com/",
  # Optional. Defaults to true: RSS autodiscovery links are rendered for the
  # feeds configured with Tableau.RSSExtension and for each webring :feed.
  autodiscovery: true,
  # Optional. Use these feeds instead of the Tableau.RSSExtension ones.
  # feeds: [%{title: "My blog", href: "/feed.xml"}],
  webrings: [
    # A hosted webring. The links point at <url>/prev, <url>/next and
    # <url>/random unless you override them.
    %{
      name: "Beambloggers",
      url: "https://beambloggers.com/",
      feed: "https://beambloggers.com/feed"
    },
    # A ring with a member list. previous/next are computed around your site
    # and wrap around at the ends of the list.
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
```

No webrings are configured by default, so nothing is rendered until you add
some.

### Webring options

| Option | Description |
| --- | --- |
| `:name` | Required. The ring name. |
| `:slug` | Short identifier, derived from `:name` when omitted. |
| `:url` | The ring's home page / hub. Also the base for the default `prev`, `next` and `random` links. |
| `:feed` | The ring's aggregated RSS/Atom feed. |
| `:site` | Your site's URL in this ring. Defaults to the extension `:site` or `config :tableau, :config, url: ...`. |
| `:members` | Ordered list of `%{name: ..., url: ..., feed: ...}` maps. |
| `:previous`, `:next`, `:random` | Override the resolved navigation links. |

Only `http` and `https` links are kept; any other URL scheme is dropped.

## Using the rings in templates

The extension puts the rings in the site token as `@site[:webrings]`. Each ring
is a `TableauWebring.Ring` struct:

```elixir
<%= for ring <- @site[:webrings] do %>
  <a href={ring.url || ring.previous}><%= ring.name %></a>
  <a href={ring.previous}>Previous</a>
  <a href={ring.random}>Random</a>
  <a href={ring.next}>Next</a>
<% end %>
```

Each ring has `name`, `slug`, `url`, `feed`, `self`, `members`, `previous`,
`next` and `random`. Members are `TableauWebring.Member` structs with `name`,
`url`, `feed` and `current` (true for your own site). The fields are the raw
values from your config, so escape them in templates that don't escape
automatically (HEEx does).

## RSS autodiscovery

Put `head_links/1` inside your layout's `<head>`:

```heex
<head>
  ...
  <%= TableauWebring.head_links(assigns) %>
</head>
```

This renders one `<link rel="alternate" type="application/rss+xml">` tag per
feed:

- the feeds configured for `Tableau.RSSExtension` (or the extension `:feeds`
  config), so webrings that pull member feeds can find yours;
- the `:feed` of every configured webring.

Set `autodiscovery: false` to render no links at all.

## License

MIT
