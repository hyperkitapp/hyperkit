require "test_helper"

class HelpersTest < Minitest::Test
  Controller = Struct.new(:shell_presentation, :shell_sheet)

  def view(controller = nil)
    Class.new(ActionView::Base) {
      include Hyperkit::Helpers
      define_method(:controller) { controller }
    }.empty
  end

  def test_a_nav_of_tab_links_with_their_words
    html = view.shell_tabs(class: "tabbar") do
      view.shell_tab("Shop", id: "shop", icon: "basket", href: "/shop") +
        view.shell_tab(id: "orders", href: "/orders", current: true) { "Orders" }
    end
    assert_equal %(<nav class="tabbar" data-shell-tabs=""><a href="/shop" data-shell-tab="shop" data-shell-icon="basket">Shop</a>) +
      %(<a href="/orders" data-shell-tab="orders" aria-current="page">Orders</a></nav>), html
  end

  def test_a_toolbar_item_is_a_link_with_an_address_and_a_button_without
    assert_match %r{\A<a [^>]*href="/lists/new"[^>]*>New list</a>\z}, view.shell_item("New list", item: "add", href: "/lists/new", present: :sheet)
    assert_match %r{\A<button type="button" data-shell-item="inspector">Nutrition</button>\z}, view.shell_item("Nutrition", item: "inspector")
    assert_includes view.shell_item("Save", item: "save", type: "submit"), %(type="submit")
  end

  def test_a_link_says_how_it_opens
    assert_equal %(<a href="/billing" data-shell="sheet" data-shell-warm="">Billing</a>),
      view.shell_link("Billing", href: "/billing", present: :sheet, warm: true)
    assert_raises(ArgumentError) { view.shell_link("Billing", href: "/billing", present: :drawer) }
  end

  def test_the_probes_meta_tags
    assert_equal %(<meta name="shell:probe" content="/probe">), view.shell_probe_tags("/probe")
    assert_includes view.shell_probe_tags("/probe", heat: true), %(<meta name="shell:probe-heat" content="on">)
  end

  def test_the_layout_says_what_the_controller_said_of_the_page
    assert_equal "", view(Controller.new).hyperkit_meta_tags
    assert_equal %(<meta name="shell:present" content="sheet">), view(Controller.new("sheet")).hyperkit_meta_tags
    assert_equal %(<meta name="shell:present" content="sheet">\n<meta name="shell:sheet" content="fit">),
      view(Controller.new("sheet", "fit")).hyperkit_meta_tags
  end

  def test_a_pane_that_is_neither_an_address_nor_true_is_refused
    assert_raises(ArgumentError) { view.shell_inspector(pane: 7) { "" } }
  end

  def test_what_the_page_itself_says_goes_on_any_element
    assert_equal({"data-shell-present" => "sheet", "data-shell-sheet" => "fit"}, Hyperkit::Attributes.page(present: :sheet, sheet: :fit))
    assert_equal({}, Hyperkit::Attributes.page)
  end
end
