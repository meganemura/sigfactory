# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/rails/tested_views"

# Where a spec gives the view of RSpec's `helper` a method that the view's
# class does not have.
class TestedViewsTest < Minitest::Test
  def opened(body, path: "spec/helpers/badges_helper_spec.rb") = Sigfactory::TestedViews.opened(path => "RSpec.describe BadgesHelper do\n#{body}\nend\n")

  def test_a_spec_that_calls_the_view_leaves_it_as_it_is
    ["it { helper.badge(1) }", "it { expect(helper.badge(1)).to eq(\"one\") }", "it { assign(:order, order)\nhelper.badge }", "let(:helper_name) { \"helper\" }"].each { |body| assert_nil opened(body), body }
  end

  def test_a_method_put_on_the_view_counts
    ["before { helper.extend(Loud) }", "before { def helper.viewer = 1 }", "before { class << helper; def viewer = 1; end }", "before { view.singleton_class.include(Loud) }",
     "before { helper.instance_eval { @viewer = 1 } }", "before { helper.define_singleton_method(:viewer) { 1 } }", "before { helper.class.include(Loud) }", "helper Loud",
     "before { helper.send(name, 1) }"].each { |body| assert_equal "spec/helpers/badges_helper_spec.rb:2", opened(body), body }
  end

  # A stub of a method that no call on the view names says nothing of the
  # view: the method it stands for is one of the view's own.
  def test_a_stub_counts_where_the_file_calls_its_name_on_the_view
    assert_nil opened("before { allow(helper).to receive(:viewer).and_return(1) }\nit { helper.badge }")
    assert_equal "spec/helpers/badges_helper_spec.rb:2", opened("before { allow(helper).to receive(:viewer).and_return(1) }\nit { helper.viewer }")
    assert_equal "spec/helpers/badges_helper_spec.rb:2", opened("before { allow(helper).to receive_messages(viewer: 1) }\nit { helper.viewer }")
    assert_equal "spec/helpers/badges_helper_spec.rb:2", opened("before { allow(helper).to receive(name) }")
  end

  # `helper Loud` in a controller is in what the booted app shows.
  def test_only_the_tests_count
    assert_nil opened("helper Loud", path: "app/controllers/orders_controller.rb")
    assert_equal "test/helpers/badges_helper_test.rb:2", opened("helper Loud", path: "test/helpers/badges_helper_test.rb")
  end
end
