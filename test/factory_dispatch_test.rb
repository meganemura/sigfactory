# frozen_string_literal: true

require "test_helper"
require "sigfactory/workspace"

# A list sends the singular strategy to the object running the example.
class FactoryDispatchTest < Minitest::Test
  def replacement(code, support: "", name: "create_list")
    files = { "spec/example_spec.rb" => code, "app/models/other.rb" => support }
    Sigfactory::Workspace.factory_group_override(files, Sigfactory::Redefined.definitions(files), name)
  end

  def test_a_caller_can_shorten_a_list_that_it_keeps
    held = lambda do |code|
      Sigfactory::Workspace.kept_factory_lists({ "list.rb" => code }, "create_list").keys.map { _1.split.last.to_i }
    end
    refute_includes held.call("a, b = create_list(:order, 2); b.name"), 2
    assert_equal [2], held.call("orders = create_list(:order, 2); orders.clear")
    assert_equal [2], held.call("def make; a, b = create_list(:order, 2); end")
    assert_equal [2], held.call("take(create_list(:order, 2))")
    assert_equal [1, 2, 3, 4], held.call("items = create_list(:order, count)")
    assert_equal [1, 2, 3, 4], held.call("items = create_list(*factory_and_count, 2)")
    assert_equal [1, 2, 3, 4], held.call("send(:create_list, :order, 2)")
    kept = Sigfactory::Workspace.kept_factory_lists({ "one.rb" => "items = create_list(:order, 3)", "two.rb" => "rows = create_list(name, 4)" }, "create_list")
    assert_equal ["FactoryBot create_list keeps order 3", "FactoryBot create_list keeps * 4"], kept.keys
    assert_empty held.call("items = create_list(:order, 2) { |order| order.save }")
  end

  def test_overrides_can_keep_the_list_through_super
    %w[create_list build_list].product(["super", "super()", "super(:order, 2)"]).each do |name, call|
      code = "class Kit < Parent; def #{name}(*); rows = #{call}; rows.shift; end; end"
      held = Sigfactory::Workspace.kept_factory_lists({ "kit.rb" => code }, name)
      assert_equal (1..4).map { "FactoryBot #{name} keeps * #{_1}" }, held.keys, code
    end
  end

  def test_only_a_flat_assignment_can_drop_the_list
    ["a, *rest", "a, (b, c)", "a, item.value", "a, @other"].each do |targets|
      code = "#{targets} = create_list(:order, 2); use(a)"
      kept = Sigfactory::Workspace.kept_factory_lists({ "list.rb" => code }, "create_list")
      assert_equal ["FactoryBot create_list keeps order 2"], kept.keys, code
    end
    ["send(:\"create_\\x6cist\", :order, 2)", 'method("create_" "list").call(:order, 2)'].each do |call|
      kept = Sigfactory::Workspace.kept_factory_lists({ "list.rb" => call }, "create_list")
      assert_equal [1, 2, 3, 4], kept.keys.map { _1.split.last.to_i }, call
    end
  end

  def test_nested_groups_can_replace_either_method
    groups = ["context 'inner' do; %s; end", "describe 'inner' do; %s; end",
              "shared_examples 'inner' do; %s; end; include_examples 'inner'"]
    groups.product(%w[create create_list send]).each do |group, method|
      ["let(:#{method}) { 1 }", "subject(:#{method}) { 1 }", "def #{method}(*) = 1",
       "define_method(:#{method}) { 1 }", "include Other"].each do |override|
        support = override == "include Other" ? "module Other; def #{method}(*) = 1; end" : ""
        source = "RSpec.describe Order do; #{group % override}; end"
        assert replacement(source, support:), source
      end
    end
  end

  def test_an_unrelated_class_leaves_the_example_alone
    body = "RSpec.describe Order do; it { create_list(:order, 3) }; end"
    refute replacement(body, support: "class OrdersController; def create = 1; end")
    refute replacement(body, support: "class Other; include FactoryBot::Syntax::Methods; def create(*) = 1; end")
    assert replacement(body + "\nRSpec.configure { |cfg| cfg.include Local }", support: "module Local; def create(*) = 1; end")
  end
end
