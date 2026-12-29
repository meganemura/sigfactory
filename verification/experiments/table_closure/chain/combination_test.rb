# frozen_string_literal: true

require "minitest/autorun"
require_relative "interaction"
require_relative "budget"
require "tmpdir"

class CombinationTest < Minitest::Test
  def test_joint_results_and_shared_producer
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def label(x) = x.to_s
        def set_one = self.title = label(item)
        def set_two = self.note = label(item)
        def listing
          text = items.map(&:name).join(",")
          text
        end
      end
    RUBY
    result = Chain::Combination.analyze(tree, {"m:::Shop#set_one" => [:void, "void"]})
    assert_equal 4, result[:gained]
    assert_equal 2, result[:supports].fetch([[:assignment, :conversion]])
    assert_equal 1, result[:supports].fetch([[:local, :join]])
    assert_equal({void: 1, absent: 2}, result[:details][:joint_statuses])
    assert_equal({2 => 1}, result[:details][:multiplicity])
  end

  def test_single_restoration_excludes_seed
    tree = Prism.parse("class Shop; def price(x) = self.amount = x; end").value
    report = Chain::Interaction.new(tree, {"p:::Shop#price(x)" => [:typed, "::Integer"]}).measure
    assert_equal 1, report[:extra]
    assert_equal 0, report[:joint]
    assert_equal({1 => 1}, report[:after])
  end

  def test_all_callers_needed_for_local_transfer
    tree = lambda do |extra|
      Prism.parse(<<~RUBY).value
        class Shop
          def listing = items.map(&:name).join(",")
          def send_list
            text = listing
            publish(text)
          end
          def publish(text) = nil
          #{extra}
        end
      RUBY
    end
    id = "p:::Shop#publish(text)"
    variant = lambda do |extra|
      scan = Chain::Source.new
      scan.scan(tree.call(extra))
      Chain::Combination.trial(scan.defs, Chain::Combination::RULES).close[id]
    end
    answer = variant.call("")
    assert_equal "::String", answer.type
    assert_includes answer.requires, :all_calls
    assert_includes answer.requires, :binding_identity
    assert_nil variant.call("def other = publish(unknown)")
  end

  def test_budget_uses_one_common_choice_across_roots
    Dir.mktmpdir do |dir|
      roots = ["x.to_s", "x.nil?"].each_with_index.map do |expr, i|
        root = File.join(dir, i.to_s)
        FileUtils.mkdir_p("#{root}/app")
        File.write("#{root}/app/shop.rb", "class Shop; def label(x) = #{expr}; end")
        root
      end
      rows = Chain::Budget.measure(roots)
      assert_equal [0, 1, 2], rows.take(3).map { _1[:most_conditional][:conditional] }
      assert_equal [4, 3, 2], rows.take(3).map { _1[:fewest_decisions][:decisions] }
    end
  end
end
