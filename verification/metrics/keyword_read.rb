# frozen_string_literal: true

require_relative "keyword_hash"

module KeywordRead
  module_function

  # Restrict the first expression to h[:literal] or a call directly
  # on its result. Stop before evaluating that outer call.
  def first_key(method)
    return unless method.body.is_a?(Prism::StatementsNode)
    expr = method.body.body.first
    return unless expr.is_a?(Prism::CallNode)
    access = expr.name == :[] ? expr : expr.receiver
    return unless access.is_a?(Prism::CallNode) && access.name == :[] && !access.block && !access.safe_navigation?
    return unless access.arguments&.arguments&.one?
    key = access.arguments.arguments.first
    return unless key.is_a?(Prism::SymbolNode)
    return unless method.parameters&.compact_child_nodes&.one?
    formal = method.parameters.requireds.first
    return unless formal.is_a?(Prism::RequiredParameterNode) && YieldSource.read?(access.receiver, formal.name)

    key.unescaped
  end

  def audit(source, snapshot, parent, signature)
    KeywordHash.audit(source, snapshot, parent, signature)
    _, klass, child = KeywordHash.definitions(source).find { |_, _, n| SuperReach.reason(n) == :formal_write }
    _, _, method = KeywordHash.definitions(parent).find { |owner, _, n| owner == klass.superclass.slice && n.name == child.name }
    name = first_key(method) or raise "unsupported first read"
    names = child.parameters.keywords.map { _1.name.to_s }
    raise "duplicate names" unless names.uniq == names
    key = names.index(name) or raise "no required keyword"
    ids = names.each_index.to_a
    SelectorReplay.verify(["import KeywordRead", "open Sigfactory.KeywordRead Sigfactory.KeywordHash KeywordPacket",
      "example (initial : Nat → Nat) (writes : Nat → List Nat) :",
      "    read false (pack #{ids.inspect} initial writes) #{key} = .value (current initial writes #{key}) :=",
      "  present _ _ (by decide) _ _ _",
      "example (initial : Nat → Nat) (writes : Nat → List Nat) :",
      "    read false (pack #{ids.inspect} initial writes) #{key} = read true (pack #{ids.inspect} initial writes) #{key} :=",
      "  (fetchDiff _ (by decide) _ _ _).mpr (by decide)"])
    puts "conditional first-key presence only"
  end

  def replay
    lines = ["import KeywordRead", "open Sigfactory.KeywordRead Sigfactory.KeywordHash"]
    tokens = {nil => 0, false => 1, true => 2, "s" => 3}
    tokens.each do |value, token|
      hash = KeywordHash::Child.new.read(x: value, y: true)
      term = "(pack [1,2] (fun _ => #{token}) (fun k => if k == 2 then [2] else #{value == false ? '[0]' : '[]'}))"
      [:x, :y, :z].each_with_index do |key, i|
        lines << "#guard read false #{term} #{i+1} == .value #{tokens.fetch(hash[key])}"
        result = begin
          ".value #{tokens.fetch(hash.fetch(key))}"
        rescue KeyError
          ".keyError"
        end
        lines << "#guard read true #{term} #{i+1} == #{result}"
      end
    end
    lines << "#guard read false (pack [] (fun _ => 0) (fun _ => [])) 0 == .unbound"
    SelectorReplay.verify(lines)
    puts "24 Ruby reads and one missing packet passed"
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.empty? ? KeywordRead.replay : KeywordRead.audit(*ARGV)
end
