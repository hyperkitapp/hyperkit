module Hyperkit
  # Hyperkit's declarations as Action View helpers. Each writes the
  # attributes docs/protocol.md defines and nothing else, so a browser draws
  # exactly what your own markup would. Every one takes `class:` and any other
  # attribute, and its words and pictures are your own markup, in its block:
  #
  #   <%= shell_tabs class: "tabbar" do %>
  #     <%= shell_tab "Shop", id: "shop", icon: "basket", href: shop_path, current: current_page?(shop_path) %>
  #     <%= shell_tab "Orders", id: "orders", icon: "shippingbox", href: orders_path %>
  #   <% end %>
  #
  # In a Rails app they are in every view. Anywhere else (Phlex, a component)
  # use Hyperkit::Attributes, which they are written with.
  module Helpers
    # The probe's meta tags: asks the app to measure how the page's screen
    # performs and post a report to `path`. With `heat`, the page also draws
    # its costliest parts over itself. Serve them from development only.
    def shell_probe_tags(path, heat: false)
      tags = [tag.meta(name: "shell:probe", content: path)]
      tags << tag.meta(name: "shell:probe-heat", content: "on") if heat
      safe_join(tags, "\n")
    end

    # What the controller said of this page (`shell_present`), as meta tags
    # for the layout's `<head>`. Nothing when it said nothing.
    def hyperkit_meta_tags
      tags = []
      present = controller.shell_presentation if respond_to?(:controller) && controller.respond_to?(:shell_presentation)
      sheet = controller.shell_sheet if present && controller.respond_to?(:shell_sheet)
      tags << tag.meta(name: "shell:present", content: present) if present
      tags << tag.meta(name: "shell:sheet", content: sheet) if sheet
      safe_join(tags, "\n")
    end

    # The tab bar: put a `shell_tab` in it for each tab, and render the same
    # tabs, with the same ids, on every page.
    def shell_tabs(**options, &block)
      content_tag(:nav, Attributes.tabs(**options), &block)
    end

    # A tab: a link, inside `shell_tabs`. Its words are `name` or its block.
    def shell_tab(name = nil, href:, **options, &block)
      shell_element(:a, name, Attributes.tab(href: href, **options), &block)
    end

    # Your page's header: the app draws its bar from it. The app hides nothing
    # of yours: hide the header in your CSS under `.shell-toolbar`
    # (hyperkit/shell.css does).
    def shell_header(**options, &block)
      content_tag(:header, Attributes.header(**options), &block)
    end

    def shell_title(text = nil, **options, &block)
      shell_element(:span, text, Attributes.title(**options), &block)
    end

    def shell_subtitle(text = nil, **options, &block)
      shell_element(:span, text, Attributes.subtitle(**options), &block)
    end

    def shell_mark(**options, &block)
      content_tag(:span, Attributes.mark(**options), &block)
    end

    # A control the app draws as a toolbar button. A tap on the button clicks
    # it. Given `href:` it is a link, else a `<button type="button">`.
    def shell_item(name = nil, item:, href: nil, **options, &block)
      if href
        shell_element(:a, name, Attributes.item(item: item, href: href, **options), &block)
      else
        shell_element(:button, name, Attributes.item(item: item, **{type: "button"}.merge(options)), &block)
      end
    end

    # The title's menu: the bar's title opens a native pull-down menu of its
    # links.
    def shell_menu(**options, &block)
      content_tag(:nav, Attributes.menu(**options), &block)
    end

    def shell_menu_group(label:, **options, &block)
      content_tag(:div, Attributes.menu_group(label: label, **options), &block)
    end

    def shell_menu_item(name = nil, href:, **options, &block)
      shell_element(:a, name, Attributes.menu_item(href: href, **options), &block)
    end

    # A link that says how it opens: `present:` is `push`, `sheet`, `popover`,
    # `window`, `dismiss`, `external` or `inline`.
    def shell_link(name = nil, href:, present:, **options, &block)
      shell_element(:a, name, Attributes.link(href: href, present: present, **options), &block)
    end

    # The page's own sidebar. With `pane:`, a wide window draws it as the
    # platform's sidebar column.
    def shell_sidebar(**options, &block)
      content_tag(:aside, Attributes.sidebar(**options), &block)
    end

    # The page's trailing column as a pane of its own.
    def shell_inspector(pane:, **options, &block)
      content_tag(:aside, Attributes.inspector(pane: pane, **options), &block)
    end

    # This page is finished, said as a Turbo Stream (Hyperkit::Streams.close).
    def shell_close_stream(to = "/") = Streams.close(to)

    # Opens an https address outside, said as a Turbo Stream.
    def shell_open_stream(url) = Streams.open_outside(url)

    private
      def shell_element(name, content, attributes, &block)
        block ? content_tag(name, attributes, &block) : content_tag(name, content, attributes)
      end
  end
end
