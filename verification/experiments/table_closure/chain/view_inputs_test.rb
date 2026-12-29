# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "view_inputs"

class ViewInputsTest < Minitest::Test
  def test_extract
    assert_nil Chain::ViewInputs.parse_view("<%%= sale %>")
    assert_nil Chain::ViewInputs.parse_view("<% if sale %>")
    assert_nil Chain::ViewInputs.parse_view("<%= sale")
    assert Chain::ViewInputs.parse_view("<% if sale -%>text<%= price %><% end %>")
  end

  def test_comment_and_shadow
    scan = Chain::ViewInputs.new
    scan.scan(Prism.parse("class Shop; def offer(item); item; end; end").value)
    expected = { scan.parameter_id(["::Shop", false, "offer"], :item) => ["field@item"] }
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      Dir.mkdir("#{root}/app/views")
      File.write("#{root}/app/views/a.erb", "<%# x.offer(@item) %><%= x.offer(@item) %>")
      File.write("#{root}/app/views/b.erb", "<% @item = replacement %><%= x.offer(@item) %>")
      counts = scan.inspect_views(root, expected)
      assert_equal 1, counts[:same_name]
      assert_equal 1, counts[:written]
      assert_equal 0, counts[:matching]
    end
  end
end
