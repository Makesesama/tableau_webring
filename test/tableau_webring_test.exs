defmodule TableauWebringTest do
  use ExUnit.Case, async: false

  setup do
    previous_rss = Application.get_env(:tableau, Tableau.RSSExtension)
    Application.delete_env(:tableau, Tableau.RSSExtension)

    on_exit(fn ->
      if previous_rss do
        Application.put_env(:tableau, Tableau.RSSExtension, previous_rss)
      else
        Application.delete_env(:tableau, Tableau.RSSExtension)
      end
    end)

    :ok
  end

  defp config(raw) do
    {:ok, config} = TableauWebring.config(raw)
    config
  end

  defp build(raw, opts \\ []) do
    site_url = Keyword.get(opts, :site_url, "https://makussu.de/")

    token = %{
      site: %{config: %Tableau.Config{url: site_url}},
      extensions: %{webrings: %{config: config(raw)}}
    }

    {:ok, token} = TableauWebring.pre_build(token)
    token
  end

  defp single_ring(raw, opts \\ []) do
    [ring] = build(%{webrings: [raw]}, opts).site.webrings
    ring
  end

  test "registers itself as the :webrings extension" do
    assert TableauWebring.__tableau_extension_key__() == :webrings
  end

  describe "hosted webrings" do
    test "derives prev, next and random from the hub url" do
      ring =
        single_ring(%{
          name: "Beambloggers",
          url: "https://beambloggers.com/",
          feed: "https://beambloggers.com/feed"
        })

      assert ring.name == "Beambloggers"
      assert ring.slug == "beambloggers"
      assert ring.url == "https://beambloggers.com/"
      assert ring.feed == "https://beambloggers.com/feed"
      assert ring.previous == "https://beambloggers.com/prev"
      assert ring.next == "https://beambloggers.com/next"
      assert ring.random == "https://beambloggers.com/random"
      assert ring.self == "https://makussu.de/"
      assert ring.members == []
    end

    test "adds a trailing slash to the hub url when joining paths" do
      ring = single_ring(%{name: "Ring", url: "https://ring.example"})

      assert ring.previous == "https://ring.example/prev"
      assert ring.next == "https://ring.example/next"
      assert ring.random == "https://ring.example/random"
    end

    test "keeps the hub path when joining paths" do
      ring = single_ring(%{name: "Ring", url: "https://ring.example/beam"})

      assert ring.previous == "https://ring.example/beam/prev"
    end

    test "explicit links win and relative links resolve against the hub" do
      ring =
        single_ring(%{
          name: "Ring",
          url: "https://ring.example/",
          previous: "https://elsewhere.example/previous",
          next: "next-page",
          random: "https://elsewhere.example/random"
        })

      assert ring.previous == "https://elsewhere.example/previous"
      assert ring.next == "https://ring.example/next-page"
      assert ring.random == "https://elsewhere.example/random"
    end

    test "has no navigation links without a hub or overrides" do
      ring = single_ring(%{name: "Ring"})

      assert ring.url == nil
      assert ring.previous == nil
      assert ring.next == nil
      assert ring.random == nil
    end
  end

  describe "member lists" do
    test "previous and next wrap around the ordered members" do
      ring =
        single_ring(%{
          name: "Small web",
          members: [
            %{name: "Ada", url: "https://ada.example/", feed: "https://ada.example/feed.xml"},
            %{name: "Me", url: "https://makussu.de"},
            [name: "Grace", url: "https://grace.example/"]
          ]
        })

      assert Enum.map(ring.members, & &1.name) == ["Ada", "Me", "Grace"]
      assert Enum.map(ring.members, & &1.current) == [false, true, false]
      assert ring.previous == "https://ada.example/"
      assert ring.next == "https://grace.example/"
      assert ring.random == nil
    end

    test "wraps around at both ends of the list" do
      members = [
        %{name: "Ada", url: "https://ada.example/"},
        %{name: "Grace", url: "https://grace.example/"}
      ]

      first = single_ring(%{name: "Ring", site: "https://ada.example/", members: members})
      assert first.previous == "https://grace.example/"
      assert first.next == "https://grace.example/"

      last = single_ring(%{name: "Ring", site: "https://grace.example/", members: members})
      assert last.previous == "https://ada.example/"
      assert last.next == "https://ada.example/"
    end

    test "matches our site ignoring scheme, www and trailing slashes" do
      ring =
        single_ring(
          %{
            name: "Ring",
            members: [
              %{name: "Me", url: "https://www.makussu.de"},
              %{name: "Ada", url: "https://ada.example/"}
            ]
          },
          site_url: "http://makussu.de/"
        )

      assert Enum.map(ring.members, & &1.current) == [true, false]
    end

    test "resolves relative member feeds against the member url" do
      ring =
        single_ring(%{
          name: "Ring",
          members: [%{name: "Ada", url: "https://ada.example/blog/", feed: "feed.xml"}]
        })

      assert hd(ring.members).feed == "https://ada.example/blog/feed.xml"
    end

    test "uses the hub's random link and hub links when our site is not a member" do
      ring =
        single_ring(%{
          name: "Ring",
          url: "https://ring.example/",
          members: [%{name: "Ada", url: "https://ada.example/"}]
        })

      assert ring.previous == "https://ring.example/prev"
      assert ring.next == "https://ring.example/next"
      assert ring.random == "https://ring.example/random"
    end

    test "prefers member links over hub links and explicit links over both" do
      members = [
        %{name: "Ada", url: "https://ada.example/"},
        %{name: "Me", url: "https://makussu.de/"},
        %{name: "Grace", url: "https://grace.example/"}
      ]

      ring = single_ring(%{name: "Ring", url: "https://ring.example/", members: members})
      assert ring.previous == "https://ada.example/"
      assert ring.next == "https://grace.example/"
      assert ring.random == "https://ring.example/random"

      override =
        single_ring(%{
          name: "Ring",
          url: "https://ring.example/",
          members: members,
          previous: "https://custom.example/prev"
        })

      assert override.previous == "https://custom.example/prev"
      assert override.next == "https://grace.example/"
    end
  end

  describe "site and slug options" do
    test "the extension :site is used when a ring has no :site" do
      token =
        build(%{
          site: "https://other.example/",
          webrings: [
            %{name: "Ring", members: [%{name: "Me", url: "https://other.example/"}]}
          ]
        })

      [ring] = token.site.webrings
      assert ring.self == "https://other.example/"
      assert hd(ring.members).current
    end

    test "a ring :site wins over the extension :site" do
      token =
        build(%{
          site: "https://other.example/",
          webrings: [
            %{name: "Ring", site: "https://ring-site.example/"}
          ]
        })

      [ring] = token.site.webrings
      assert ring.self == "https://ring-site.example/"
    end

    test "derives the slug from the name unless given" do
      assert single_ring(%{name: "The Small Web!"}).slug == "the-small-web"
      assert single_ring(%{name: "!!!", slug: "custom-slug"}).slug == "custom-slug"
      assert single_ring(%{name: "!!!"}).slug == "webring"
    end

    test "accepts webrings as keyword lists" do
      ring = single_ring(name: "Ring", url: "https://ring.example/")

      assert ring.name == "Ring"
      assert ring.previous == "https://ring.example/prev"
    end
  end

  describe "rss autodiscovery" do
    test "uses the Tableau.RSSExtension feed" do
      Application.put_env(:tableau, Tableau.RSSExtension,
        enabled: true,
        title: "My blog",
        description: "Posts"
      )

      token = build(%{webrings: []})

      assert token.site.webring_feeds == [
               %{title: "My blog", href: "https://makussu.de/feed.xml"}
             ]

      assert TableauWebring.head_links(token) ==
               ~s(<link rel="alternate" type="application/rss+xml" title="My blog" href="https://makussu.de/feed.xml" />)
    end

    test "uses every enabled feed of a multi-feed Tableau.RSSExtension" do
      Application.put_env(:tableau, Tableau.RSSExtension,
        enabled: true,
        title: "Blog",
        feeds: [
          posts: [title: "Posts"],
          til: [title: "TIL", enabled: true],
          draft: [title: "Draft", enabled: false]
        ]
      )

      token = build(%{webrings: []})

      assert token.site.webring_feeds == [
               %{title: "Posts", href: "https://makussu.de/posts.xml"},
               %{title: "TIL", href: "https://makussu.de/til.xml"}
             ]
    end

    test "does not pick up a disabled Tableau.RSSExtension" do
      Application.put_env(:tableau, Tableau.RSSExtension, enabled: false, title: "My blog")

      token = build(%{webrings: []})

      assert token.site.webring_feeds == []
      assert TableauWebring.head_links(token) == ""
    end

    test "adds the feed of every webring that has one" do
      token =
        build(%{
          webrings: [
            %{
              name: "Beambloggers",
              url: "https://beambloggers.com/",
              feed: "https://beambloggers.com/feed"
            }
          ]
        })

      assert token.site.webring_feeds == [
               %{title: "Beambloggers webring", href: "https://beambloggers.com/feed"}
             ]

      links = TableauWebring.head_links(token)
      assert links =~ ~s(title="Beambloggers webring" href="https://beambloggers.com/feed")
    end

    test "combines the site feed with the ring feeds" do
      Application.put_env(:tableau, Tableau.RSSExtension, enabled: true, title: "My blog")

      token =
        build(%{
          webrings: [
            %{
              name: "Beambloggers",
              url: "https://beambloggers.com/",
              feed: "https://beambloggers.com/feed"
            }
          ]
        })

      assert token.site.webring_feeds == [
               %{title: "My blog", href: "https://makussu.de/feed.xml"},
               %{title: "Beambloggers webring", href: "https://beambloggers.com/feed"}
             ]
    end

    test "explicit :feeds replace the Tableau.RSSExtension feeds" do
      Application.put_env(:tableau, Tableau.RSSExtension, enabled: true, title: "My blog")

      token =
        build(%{
          feeds: [
            %{title: "Custom", href: "/custom.xml"},
            "https://other.example/atom.xml"
          ],
          webrings: []
        })

      assert token.site.webring_feeds == [
               %{title: "Custom", href: "https://makussu.de/custom.xml"},
               %{title: "RSS", href: "https://other.example/atom.xml"}
             ]
    end

    test "autodiscovery can be turned off" do
      Application.put_env(:tableau, Tableau.RSSExtension, enabled: true, title: "My blog")

      token =
        build(%{
          autodiscovery: false,
          webrings: [
            %{
              name: "Beambloggers",
              url: "https://beambloggers.com/",
              feed: "https://beambloggers.com/feed"
            }
          ]
        })

      assert token.site.webring_feeds == []
      assert TableauWebring.head_links(token) == ""
    end

    test "resolves feed links against a site url without a trailing slash" do
      Application.put_env(:tableau, Tableau.RSSExtension, enabled: true, title: "My blog")

      token = build(%{webrings: []}, site_url: "https://makussu.de")

      assert token.site.webring_feeds == [
               %{title: "My blog", href: "https://makussu.de/feed.xml"}
             ]
    end

    test "escapes feed titles" do
      token =
        build(%{
          feeds: [%{title: ~s(A & B "quoted"), href: "/feed.xml"}],
          webrings: []
        })

      assert TableauWebring.head_links(token) ==
               ~s(<link rel="alternate" type="application/rss+xml" title="A &amp; B &quot;quoted&quot;" href="https://makussu.de/feed.xml" />)
    end

    test "head_links also takes the site token directly" do
      token = build(%{feeds: [%{title: "Feed", href: "/feed.xml"}], webrings: []})

      assert TableauWebring.head_links(token.site) =~ ~s(title="Feed")
    end

    test "head_links returns an empty string without feed data" do
      assert TableauWebring.head_links(%{}) == ""
      assert TableauWebring.head_links(%{site: %{}}) == ""
    end
  end

  describe "url safety" do
    test "keeps only http and https links" do
      ring =
        single_ring(%{
          name: "Ring",
          url: "https://ring.example/",
          previous: "javascript:alert(1)",
          random: "data:text/html,<h1>hi</h1>",
          next: "HTTPS://ok.example/next",
          feed: "javascript:alert(2)"
        })

      # unsafe overrides are dropped, so the hub links apply instead
      assert ring.previous == "https://ring.example/prev"
      assert ring.random == "https://ring.example/random"
      assert ring.next == "HTTPS://ok.example/next"
      assert ring.feed == nil

      bare =
        single_ring(%{
          name: "Ring",
          previous: "javascript:alert(1)",
          random: "data:text/html,<h1>hi</h1>",
          next: "vbscript:msgbox(1)"
        })

      assert bare.previous == nil
      assert bare.random == nil
      assert bare.next == nil
    end

    test "drops unsafe member links and feeds" do
      ring =
        single_ring(%{
          name: "Ring",
          members: [
            %{name: "Bad", url: "javascript:alert(1)", feed: "javascript:alert(2)"},
            %{name: "Good", url: "https://good.example/", feed: "https://good.example/feed.xml"}
          ]
        })

      [bad, good] = ring.members
      assert bad.url == nil
      assert bad.feed == nil
      assert good.url == "https://good.example/"
      assert good.feed == "https://good.example/feed.xml"
    end

    test "drops unsafe autodiscovery feeds" do
      token =
        build(%{
          feeds: [
            %{title: "Bad", href: "javascript:alert(1)"},
            %{title: "Good", href: "/feed.xml"}
          ],
          webrings: []
        })

      assert token.site.webring_feeds == [%{title: "Good", href: "https://makussu.de/feed.xml"}]
    end
  end

  describe "config validation" do
    test "raises when a webring is missing a name" do
      assert_raise ArgumentError, ~r/missing a :name/, fn ->
        TableauWebring.config(%{webrings: [%{url: "https://ring.example/"}]})
      end
    end

    test "raises when a webring is not a map or keyword list" do
      assert_raise ArgumentError, ~r/invalid webring config/, fn ->
        TableauWebring.config(%{webrings: ["https://ring.example/"]})
      end
    end

    test "defaults to no webrings" do
      token = build(%{})

      assert token.site.webrings == []
      assert token.site.webring_feeds == []
    end
  end
end
