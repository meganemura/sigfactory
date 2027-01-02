# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/rails/tested_views"

# Where a spec gives the view of RSpec's `helper` a method that the view's
# class does not have.
class TestedViewsTest < Minitest::Test
  def direct(body, other = "")
    test = "class ShelfHelperTest < ActionView::TestCase\n  test('label') { #{body} }\nend"
    Sigfactory::TestedViews.direct_tests("test/helper_test.rb" => test, "test/other.rb" => other)
  end

  def test_a_direct_test_calls_only_the_helpers_it_names
    assert_equal({ "ShelfHelperTest" => ":cost label" }, direct("view.label; view.send(:cost, 1)"))
    ["view", "f(view)", "view.send(name)", "view.extend(M)", "view.send(:class_eval, text)",
     "view.singleton_class", "view.public_send(:label)", "view.label; @view = nil", "self.view.label",
     "view.label; instance_variable_set(name, obj)", "view.label; def view = nil"].each do |body|
      assert_empty direct(body), body
    end
  end

  def test_the_memoized_view_can_be_set_by_another_name
    ["send(:instance_variable_set, '@vi' + 'ew', fake)", "public_send(name, key, fake)",
     "method(name).call(key, fake)", "write(self)", "stubs(name)", "instance_exec { write }", "binding.eval(text)"].each do |change|
      assert_empty direct("#{change}; view.label"), change
    end
    assert_empty direct("view.label", "def change(test, key, value) = test.instance_variable_set(key, value)")
  end

  def test_only_followed_calls_on_the_test_can_precede_a_view_read
    assert_empty direct("seed; view.label", "module ShelfHelper; def seed = other; end")
    assert_empty direct("seed; view.label", 'module ShelfHelper; def seed = :method.to_proc.call(self, "instance_" + "variable_set").call("@vi" + "ew", fake); end')
    test = "class ShelfHelperTest < ActionView::TestCase; def item = books(:one); test('label') { assert_equal item, view.label }; end"
    texts = { "test/helper_test.rb" => test }
    assert_empty Sigfactory::TestedViews.direct_tests(texts)
    assert_equal({ "ShelfHelperTest" => "label" }, Sigfactory::TestedViews.direct_tests(texts, ["books"]))
  end

  def test_assertions_and_fixture_readers_can_also_be_helpers
    assert_equal({ "ShelfHelperTest" => "label" }, direct("assert(true); view.label"))
    ["def assert(*) = other", "alias assert other", "attr_reader :assert",
     'def assert(*); [self, "instance_" + "variable_set"].reduce(&("met" + "hod").to_sym).call("@vi" + "ew", fake); end'].each do |change|
      assert_empty direct("assert(true); view.label", "module ShelfHelper; #{change}; end"), change
    end
    texts = { "test/helper_test.rb" => "class ShelfHelperTest < ActionView::TestCase; test('label') { books(:one); view.label }; end",
              "app/helpers/shelf_helper.rb" => "module ShelfHelper; def books(*) = other; end" }
    assert_empty Sigfactory::TestedViews.direct_tests(texts, ["books"])
  end

  def test_another_helper_can_replace_the_memo_on_the_test
    ['obj = self; obj.public_send("met" + "hod", "instance_" + "variable_set").call("@vi" + "ew", fake)',
     'obj = self; obj.public_send(:public_method, key).call(name, fake)',
     "public_send(writer, key, value)", "self.send(writer, key, value)",
     "target.public_send(writer, key, value)", "method(writer).call(key, value)",
     "Object.instance_method(name).bind_call(self, key, value)",
     "Object.public_instance_method(name).bind(self).call(key, value)",
     "Object.send(name, writer).bind_call(self, key, value)",
     "method(:send).call(writer, key, value)"].each do |write|
      helper = "module ShelfHelper; def seed; #{write}; end; end"
      assert_empty direct("view.label", helper), helper
    end
  end

  def test_public_send_needs_a_known_selector_at_every_call
    body = "def self.pick(set, op); set.records.public_send(op, 1); end; Box.pick(items, :first)"
    assert_equal({ "ShelfHelperTest" => "label" }, direct("view.label", body))
    ["Box.pick(items, action)", "Box.pick(*args)", "Box.pick(items, :method)",
     "Box.pick(items, :public_send)", "alias choose pick", "method(:pick)"].each do |extra|
      assert_empty direct("view.label", "#{body}; #{extra}"), extra
    end
    ["op = action", "op ||= action", "items.each { |op| set.records.public_send(op, 1) }"].each do |write|
      assert_empty direct("view.label", body.sub("set.records", "#{write}; set.records")), write
    end
  end

  def test_a_second_definition_can_change_the_selector_through_super
    helper = <<~RUBY
      module ShelfOps
        def target_record = self
        def pick(op)
          target_record.public_send(op, "instance_" + "variable_set").call("@vi" + "ew", fake)
        end
      end
      module ShelfHelper
        include ShelfOps
        def pick(op) = super(:method)
        def seed = pick(:first)
      end
    RUBY
    assert_empty direct("view.label", helper)
  end

  def test_a_writer_in_the_helper_also_changes_the_view_on_the_test
    ["attr_writer %s[view]", "attr_accessor *%i[view]", "attr :controller, true", "attr_writer name", "send(:attr_writer, name)",
     "attr_writer 'vi' + 'ew'", "alias store view=", "attr_writer *names", "attr_accessor *NAMES"].each do |writer|
      assert_empty direct("view.label", "module ShelfHelper; #{writer}; end"), writer
    end
    assert_equal({ "ShelfHelperTest" => "label" }, direct("view.label", "class Book; NAMES = %i[id title]; attr_accessor *NAMES; end"))
  end

  def test_a_forwarded_proc_must_still_be_the_block_parameter
    assert_equal({ "ShelfHelperTest" => "label" }, direct("view.label", "def pass(&b); items.each(&b); end"))
    assert_empty direct("view.label", "def pass(&b); b = token; items.each(&b); end")
    assert_empty direct("view.label", "def pass(&b); end; def other(b); items.each(&b); end")
  end

  def test_the_included_helper_can_supply_a_setup_hook
    ["def setup; super; change; end", "def before_setup = change", "alias after_setup change",
     "def run_callbacks(*) = change", "attr_reader :setup"].each do |hook|
      assert_empty direct("view.label", "module ShelfHelper; #{hook}; end"), hook
    end
    dispatch = '[self, "instance_" + "variable_set"].reduce(&("met" + "hod").to_sym).call("@vi" + "ew", fake)'
    assert_empty direct("view.label", "module ShelfHelper; def setup; super; #{dispatch}; end; end")
    assert_empty direct("view.label", "class ActiveSupport::TestCase; setup { #{dispatch} }; end")
  end

  def test_a_direct_test_can_lose_the_reader_or_its_controller
    ["class ShelfHelperTest; end", "class Another < ShelfHelperTest; end", "def view = nil",
     "ActionView::TestCase.prepend(Custom)", "def setup_with_controller = nil", "@controller = fake",
     "def view_context = nil", "attr_reader :view", "stubs(:view)"].each do |other|
      assert_empty direct("view.label", other), other
    end
  end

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

  # RSpec puts the constant of that name on the view, and a helper of a base
  # class reaches every view below it.
  def test_a_nearer_helper_that_a_spec_makes_counts
    ["module ApplicationHelper; end", "ApplicationHelper = Module.new", "Object::ApplicationHelper = Module.new", "ApplicationHelper ||= Module.new",
     "ActionController::Base.helper(Loud)", "ApplicationController.helper_method(:viewer)", "ActionController::Base.clear_helpers",
     "ActionController::Base.include_all_helpers = false"].each { |body| assert_equal "spec/helpers/badges_helper_spec.rb:2", opened(body), body }
    assert_nil opened("it { expect(ApplicationHelper).to be_a(Module) }")
  end

  # The booted app shows what every process sets, and not what the process of
  # the tests alone does.
  def test_helpers_chosen_for_one_environment_count
    chosen = ->(path, text) { Sigfactory::TestedViews.opened(path => text) }
    set = "config.action_controller.include_all_helpers = false"
    assert_equal "config/environments/test.rb:1", chosen.("config/environments/test.rb", set)
    ["#{set} if Rails.env.test?", "Rails.env.test? && ActionController::Base.helper(Loud)", "return unless Rails.env.test?\nActionController::Base.helper(Loud)",
     "on_load(:action_controller) do\n  next if Rails.env.production?\n  helper Loud\nend", "case Rails.env\nwhen \"test\" then ActionController::Base.clear_helpers\nend"].each do |text|
      assert chosen.("config/initializers/helpers.rb", text), text
    end
    assert_nil chosen.("config/application.rb", set)
    assert_nil chosen.("config/initializers/helpers.rb", "ActionController::Base.helper(Loud)\nputs 1 if Rails.env.test?")
    assert_nil chosen.("app/controllers/orders_controller.rb", "class OrdersController\n  helper Loud\n  helper_method :viewer\n  def viewer\n    return 1 if params\n    helper.badge(1)\n  end\nend")
  end

  # `helper Loud` in a controller is in what the booted app shows.
  def test_only_the_tests_count
    assert_nil opened("helper Loud", path: "app/controllers/orders_controller.rb")
    assert_equal "test/helpers/badges_helper_test.rb:2", opened("helper Loud", path: "test/helpers/badges_helper_test.rb")
  end
end
