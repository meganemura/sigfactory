# frozen_string_literal: true

require "test_helper"

# Where a template hands its Jbuilder builder on, which takes the list of the
# calls on a polymorphic belongs_to away (RecordCalls).
class HeldBuildersTest < Minitest::Test
  # A page as Jbuilder's handler compiles it.
  def page(text)
    "__already_defined = defined?(json); json||=JbuilderTemplate.new(self); #{text}\n      json.target! unless (__already_defined && __already_defined != \"method\")"
  end

  def held?(text) = Sigfactory::HeldBuilders.held?(text, page: true)

  def test_a_page_that_only_writes_its_json_hands_the_builder_to_no_one
    ["json.title @order.title", "json.extract! @order, :id, :note", "json.(order, :id)", "json.partial! 'orders/order', order: @order", "json.total do\n  json.cents 3\nend",
     "json.lines(@order.lines) { |line| json.price line.price }", "json.lines(@order.lines) { |line| keep(line) }", "json.array!(@orders) { |order| keep(order) }",
     "json.total do |inner|\n  inner.cents 3\nend", "json.cache!(@order) do |one|\n  one.total { |two| two.cents 3 }\nend", "json.set!(:lines, @lines) { |line| keep(line) }",
     "json.title local_assigns[:title]", "json.title local_assigns.fetch(:title, nil)", "@order.json = 1", "json.title(yield)", "json.total(1, **given) { |line| keep(line) }", "json.price order.public_send(:price)", "order.instance_eval { price }"].each do |text|
      refute held?(page(text)), text
    end
  end

  def test_a_page_that_hands_its_builder_on_holds_it
    ["@note.subject = json", "keep(json)", "render 'x', json: json", "one = json", "@json = json", "json.total { |inner| keep(inner) }", "json.total { keep(json) }", "json.total { keep(_1) }", "json.total { keep(it) }",
     "json.cache!(@order) { |one| one.total { |two| keep(two) } }", "json.set!(:total) { |one| keep(one) }", "json.lines(*given) { |one| keep(one) }", "json.total { |*all| keep(all) }", "json.total(&keep)",
     "json.instance_eval { keep(self) }", "json.child! { |one| [one] }", "keep((json))", "keep(JbuilderTemplate.new(self))", "class JbuilderTemplate\nend", "keep(local_assigns)", "keep(local_assigns[:json])",
     "keep(local_assigns[name])", "keep(binding)", "'Jbuilder'.constantize", "[json]", "json || 1", "json.total 1 if keep = json", "json.total(**{}) { |one| keep(one) }", "json.set!(:total, **{}) { |one| keep(one) }",
     "eval(\"keep(json)\")", "instance_eval(\"keep(json)\")", "instance_eval(&keep)", "Kernel.binding.local_variable_get(:json)", "proc {}.binding", "send(:binding)", "method(:binding)", "send(name)", "Kernel.public_send(\"bin\" + \"ding\")",
     "render(inline: text, type: :jbuilder)"].each do |text|
      assert held?(page(text)), text
    end
  end

  # A partial gets its `json` from the render, and names no class.
  def test_a_partial_with_no_builder_of_its_own
    assert held?("@note.subject = json")
    assert held?("yield :head\nkeep(json)")
    refute held?("yield :head\njson.title 1")
    refute held?("link_to 'json', '/orders.json'")
    refute held?("<%= button_to 'a', '/', method: :delete do %>\n<% end %>")
    assert held?("<%= button_to json do %>\n<% end %>")
    assert held?("<%= link_to send(name) do %>\n<% end %>")
    refute Sigfactory::HeldBuilders.held?("render json: json", page: false)
  end

  # A block that a page hands to a helper has the locals of the page.
  def test_a_text_that_reaches_the_locals_of_a_page
    ["def head(&block) = block.binding.local_variable_get(:json)", "block.send(:binding)", "render inline: text, type: :jbuilder"].each { assert Sigfactory::HeldBuilders.reaches?(_1), _1 }
    ["ERB.new(text).result(binding)", "gem \"jbuilder\", \"2.15.1\"", "require \"jbuilder\"", "generate jbuilder: true", "json.binding_kind"].each { refute Sigfactory::HeldBuilders.reaches?(_1), _1 }
  end

  def test_the_list_of_a_rename_tool_stands_beside_pages_of_jbuilder_and_tests_of_images
    posers = %w[BasicObject Jbuilder JbuilderTemplate Vips::Image]
    open = ->(texts) { Sigfactory::RecordCalls.held_open(texts, Set["subject"], posers, texts.keys.grep(/views/).to_set) }

    assert_nil open.({ "app/views/orders/show.json.jbuilder" => page("json.title @order.title"), "test/images_test.rb" => "assert_equal 8, Vips::Image.black(8, 8).width", "config/initializers/vips.rb" => "Vips.block_untrusted(true)" })
    assert_nil open.({ "app/models/order.rb" => "def page(json) = keep(json)" })
    assert_equal "app/views/a.json.jbuilder", open.({ "app/views/a.json.jbuilder" => page("@note.subject = json") })
    assert_equal "app/views/a.html.erb", open.({ "app/views/a.html.erb" => "@note.subject = json" })
    assert_equal "app/models/order.rb", open.({ "app/models/order.rb" => "def page = Jbuilder.new" })
    assert_equal "app/models/order.rb", open.({ "app/models/order.rb" => "note.subject = Vips::Image.black(8, 8)" })
    assert_equal "app/models/order.rb", open.({ "app/models/order.rb" => "Picture = Vips::Image" })
  end
end
