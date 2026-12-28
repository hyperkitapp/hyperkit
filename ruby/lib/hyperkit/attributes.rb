module Hyperkit
  # Hyperkit's declarations as hashes of attributes: what docs/protocol.md
  # defines and nothing else, so a browser draws exactly what your own markup
  # would. Give one to whatever writes your tags:
  #
  #   tag.nav(**Hyperkit::Attributes.tabs)                       # Action View
  #   nav(**Hyperkit::Attributes.tabs) { ... }                   # Phlex
  #
  # Every method takes any other attribute you give it (`class:`, `href:`,
  # `data:`) and hands it back with its own. Hyperkit::Helpers writes the
  # tags for Action View.
  module Attributes
    # The values a link's `data-shell` can say (the protocol's "How a
    # navigation is presented").
    PRESENTATIONS = %w[push sheet popover window dismiss external root inline].freeze

    module_function

    # The tab bar: your navigation, `<nav data-shell-tabs>`. With `hidden`,
    # the app keeps the tabs and hides the bar while this page is on top.
    def tabs(hidden: false, **rest)
      declare(rest, "data-shell-tabs" => hidden ? "hidden" : "")
    end

    # A tab: a link with `data-shell-tab`. `id` is the tab's stable id, not
    # the element's. `account: true` says the tab is the person, not a
    # section; `account: false` says a tab with the id `account` is a section
    # after all.
    def tab(id:, icon: nil, current: false, root: nil, section: nil, section_icon: nil,
            place: nil, label: nil, account: nil, **rest)
      declare(rest,
        "data-shell-tab" => id.to_s,
        "data-shell-icon" => icon,
        "aria-current" => (current ? "page" : nil),
        "data-shell-root" => root,
        "data-shell-section" => section,
        "data-shell-section-icon" => section_icon,
        "data-shell-place" => place,
        "data-shell-label" => label,
        "data-shell-account" => flag(account))
    end

    # Your page's header: the app draws its bar from it. `title` says the
    # title as a value on the header itself.
    def header(title: nil, **rest)
      declare(rest, "data-shell-chrome" => "header", "data-shell-title" => title)
    end

    # A title: inside the header, the bar's title; inside a menu item, the
    # item's words.
    def title(**rest) = declare(rest, "data-shell-title" => "")

    # The line under a title.
    def subtitle(**rest) = declare(rest, "data-shell-subtitle" => "")

    # A picture beside the bar's title.
    def mark(**rest) = declare(rest, "data-shell-mark" => "")

    # A control the app draws as a toolbar button. `item` is its role: `back`,
    # `close`, `action`, `account`, `sidebar`, `inspector`, or a name of your
    # own. `present` is how its link opens.
    def item(item:, icon: nil, label: nil, toolbar_only: false, present: nil, **rest)
      declare(rest,
        "data-shell-item" => item.to_s,
        "data-shell-icon" => icon,
        "data-shell-label" => label,
        "data-shell-toolbar" => (toolbar_only ? "only" : nil),
        "data-shell" => presentation(present))
    end

    # The title's menu, `<nav data-shell-menu>`.
    def menu(**rest) = declare(rest, "data-shell-menu" => "")

    # A section of the title's menu, headed by `label`.
    def menu_group(label:, **rest)
      declare(rest, "role" => "group", "aria-label" => label)
    end

    # An item of the title's menu: a link. `current` is the page in view.
    def menu_item(icon: nil, label: nil, current: false, present: nil, **rest)
      declare(rest,
        "data-shell" => presentation(present),
        "data-shell-icon" => icon,
        "data-shell-label" => label,
        "aria-current" => (current ? "page" : nil))
    end

    # A link that says how it opens: `data-shell`.
    def link(present:, under: nil, warm: false, **rest)
      declare(rest,
        "data-shell" => presentation(present),
        "data-shell-under" => under,
        "data-shell-warm" => (warm ? "" : nil))
    end

    # The page's own sidebar. With `pane`, it is also a page of its own: an
    # address, or true for the page's own.
    def sidebar(pane: nil, **rest)
      declare(rest, "data-shell-sidebar" => "", "data-shell-pane" => pane(pane))
    end

    # The page's trailing column as a pane of its own.
    def inspector(pane:, **rest)
      declare(rest, "data-shell-inspector" => "", "data-shell-pane" => pane(pane))
    end

    # How the page itself is presented, said in its own markup (on `<body>`,
    # say): for a page reached with no page load.
    def page(present: nil, sheet: nil, **rest)
      declare(rest, "data-shell-present" => presentation(present), "data-shell-sheet" => sheet&.to_s)
    end

    def presentation(value)
      return if value.nil?

      value = value.to_s
      return value if PRESENTATIONS.include?(value)

      raise ArgumentError, "a presentation is one of #{PRESENTATIONS.join(", ")}, got: #{value.inspect}"
    end

    def declare(rest, declared)
      rest.merge(declared.compact)
    end
    private_class_method :declare

    def flag(value)
      case value
      when true then ""
      when false then "false"
      end
    end
    private_class_method :flag

    def pane(address)
      case address
      when String then address
      when true then ""
      when false, nil then nil
      else raise ArgumentError, "a pane is an address or true, got: #{address.inspect}"
      end
    end
    private_class_method :pane
  end
end
