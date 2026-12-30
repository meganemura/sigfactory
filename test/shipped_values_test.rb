# frozen_string_literal: true

require "test_helper"
require "sigfactory/contracts"
require "rbs"
require "prism"

# Finds a type that the gem ships for a method of a library and that nothing
# holds to a value of the method. A case of test/probes/ does so where the
# shop's bundle holds the gem, else assert_shipped_type_holds in the
# contract's test. A
# certificate does not do it, since it looks at the observations and not at
# the shipped type.
#
# It looks for a call of the method's name, on any receiver, in the programs
# that the cases run, and says which names no case calls. Two owners of one
# name count as one: a call of Time#noon says nothing of a wrong type for
# ActiveSupport::TimeWithZone#noon, so call the name on each owner. A name
# with a placeholder, such as one a macro makes for each model, is not looked
# for, and neither is a type that the shop withholds told from one it writes.
class ShippedValuesTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  # A type whose every overload returns untyped or void has no value to be
  # held to. What it says of a block is not looked at here.
  def silent?(member)
    text = "class A\n  def a: #{member.type.gsub(/%\{\w+\}/, "Object")}\nend\n"
    overloads = RBS::Parser.parse_signature(text).last.first.members.first.overloads
    overloads.all? { [RBS::Types::Bases::Any, RBS::Types::Bases::Void].include?(_1.method_type.type.return_type.class) }
  end

  # The names of the calls in a Ruby text, `&:name` among them.
  class Calls < Prism::Visitor
    def self.in(text) = new.tap { Prism.parse(text).value.accept(_1) }.names

    attr_reader :names

    def initialize
      @names = Set.new
      super
    end

    def visit_call_node(node)
      names << node.name.to_s
      super
    end

    def visit_block_argument_node(node)
      names << node.expression.unescaped if node.expression.is_a?(Prism::SymbolNode)
      super
    end
  end

  # The Ruby texts of the programs that a case file runs: what it writes into
  # the shop, or the source of each case. bin/probe reads a file in this way.
  def programs(path)
    holder = Module.new
    evaluate(holder, File.read(path), path)
    if holder.const_defined?(:SHOP, false)
      shop = holder.const_get(:SHOP)
      return shop.fetch("write", {}).select { |file, _| file.end_with?(".rb") }.values + shop.fetch("insert", []).map(&:last)
    end
    return [] unless holder.const_defined?(:CASES, false)
    holder.const_get(:CASES).grep(Array).flat_map { |row| row[1].is_a?(Hash) ? row[1].values : [row[1]] }.grep(String).uniq
  end

  # A text evaluated in a module sees the locals around the call, so only
  # these names are there.
  def evaluate(__holder, __text, __path) = __holder.module_eval(__text, __path)

  def unheld(members, probes, held)
    called = probes.map { Calls.in(_1) }.reduce(Set.new, :|)
    members.reject { silent?(_1) || _1.name.include?("%{") || called.include?(_1.name) || held.include?("#{_1.owner}##{_1.name}") }.map { "#{_1.owner}##{_1.name}" }
  end

  def test_each_shipped_type_is_held_to_a_value
    probes = Dir[File.join(ROOT, "test/probes/**/*cases*.rb")].flat_map { programs(_1) }
    held = Dir[File.join(ROOT, "verification/contracts/**/*_test.rb")].flat_map { File.read(_1).scan(/assert_shipped_type_holds "\w+", "([^"]+)"/).flatten }
    assert_empty unheld(Sigfactory::Contracts.shipped.flat_map { _1.typed + _1.answered }, probes, held),
      "No case holds these shipped types to a value. Call each in a case of test/probes/, or see assert_shipped_type_holds in verification/contracts/contract_case.rb"
  end

  def member(name, type) = Sigfactory::Contracts.shipped.first.typed.first.with(owner: "Paper::Sheet", name:, type:)

  def test_a_method_that_no_case_names_is_told
    fold = member("fold", "() -> ::String")
    assert_equal ["Paper::Sheet#fold"], unheld([fold], ["sheet.unfold", "sheet.fold?", "sheet.fold_all"], [])
    assert_empty unheld([fold], ["sheet.fold(1)"], [])
    # A name that no program calls is no call: a comment, a key, a def.
    assert_equal ["Paper::Sheet#fold"], unheld([fold], ["# sheet.fold\nx = { \"fold\" => :fold, fold: 1 }\ndef fold = 1"], [])
    assert_empty unheld([fold], ["sheets.map(&:fold)"], [])
    assert_empty unheld([member("%", "() -> ::String")], ["sheet % 2"], [])
    assert_empty unheld([fold], [], ["Paper::Sheet#fold"])
    assert_empty unheld([member("fold", "() -> untyped | (untyped) { (::String) -> untyped } -> void")], [], [])
    assert_equal ["Paper::Sheet#fold"], unheld([member("fold", "() -> untyped | (untyped) -> bool")], [], [])
  end
end
