# frozen_string_literal: true

require "minitest/autorun"
require_relative "trial"

class GraphTest < Minitest::Test
  def graph(source, modes = [])
    tree = Prism.parse(source)
    assert tree.success?
    scanner = Chain::Source.new.initialize_mode(modes)
    scanner.scan(tree.value)
    scanner.build
  end

  def test_new_pass_write_read_and_call
    g = graph(<<~RUBY)
      class Shop
        def initialize(label)
          @label = label
        end
        def title = @label
      end
      class Sale
        def title(value) = Shop.new(value).title
      end
    RUBY
    assert_empty g.close
    decision = "p:::Sale#title(value)"
    answer = g.close({decision => "::String"})
    assert_equal 5, answer.size
    found = answer.fetch("m:::Sale#title")
    assert_equal 4, found.depth
    assert_equal Set[decision], found.decisions
    assert_includes found.requires, :after_initialization
    assert_includes found.requires, :ordinary_new
    assert_includes found.requires, :all_calls
    assert_equal "::String", found.type
  end

  def test_cycle_needs_a_seed
    g = graph("class Shop; def left = right; def right = left; end")
    assert_empty g.close
    assert_equal 2, g.close({"m:::Shop#left" => "::Integer"}).size
    assert_raises(RuntimeError) { g.close({"m:::Shop#left" => "::Object"}) }
  end

  def test_receiver_is_a_second_dependency
    g = graph("class Shop; def item(x) = x.title; def title = 'tea'; end", [:receiver])
    key = "p:::Shop#item(x)"
    refute g.close.key?("m:::Shop#item")
    result = g.close({key => "::Shop"}).fetch("m:::Shop#item")
    assert_equal "::String", result.type
    assert_includes result.requires, :receiver_lookup
    refute g.close({key => "::Sale"}).key?("m:::Shop#item")
  end

  def test_hide_and_conflicts
    g = graph("class Shop; def title = 'tea'; def tag = title; end")
    trial = Chain::Trial.new(g, g.rows.keys.to_h { [_1, [:typed, "::String"]] })
    assert_equal [[:agree]], trial.hide.values.map(&:first).uniq
    assert_empty trial.give
    g = graph("class Shop; def title = flag ? 'tea' : 1; end", [:branch])
    assert_empty g.close
  end
end
