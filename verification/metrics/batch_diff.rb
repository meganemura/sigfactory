# frozen_string_literal: true

require "prism"
require_relative "batch_schema"
require_relative "../lean/selector_replay"

# Only fixed syntax and bounded decimal integers reach Lean.
module BatchDiff
  extend self

  def extract(source, singleton: false)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    call = tree.value.statements.body.first
    return unless call.is_a?(Prism::CallNode) && call.name == :insert_all && call.call_operator == "."
    return unless call.receiver.is_a?(Prism::ConstantReadNode) && !call.block
    return unless call.arguments&.arguments&.one?
    array = call.arguments.arguments.first
    return unless array.is_a?(Prism::ArrayNode) && (singleton ? array.elements.one? : array.elements.size.between?(2, 24))
    rows = array.elements.map do |row|
      return unless row.is_a?(Prism::HashNode) && row.elements.size == 3
      row.elements.zip(%w[id: alternate: payload:]).map do |pair, field|
        return unless pair.is_a?(Prism::AssocNode) && pair.key.slice == field
        val = pair.value
        return unless val.is_a?(Prism::IntegerNode) && val.slice.match?(/\A(?:0|[1-9][0-9]{0,8})\z/)
        val.value
      end
    end
    [call.receiver.name, rows]
  end

  def entry(row)
    "⟨#{row.join(",")}⟩"
  end

  def literal(rows)
    "([#{rows.map { entry(_1) }.join(",")}] : List Entry)"
  end

  def classify(left, right, schema: nil)
    owner, xs = extract(left)
    other, ys = extract(right)
    return :unsupported unless xs && ys && owner == other && xs.size == ys.size
    return :unsupported_schema if schema && !BatchSchema.accepts?(schema, owner)
    changed = xs.each_index.reject { xs[_1] == ys[_1] }
    i = changed.first
    return :unsupported unless i && changed == [i, i + 1] && xs[i, 2].reverse == ys[i, 2]
    a, b = xs[i, 2]
    statement = "(#{literal(xs)}.foldl accept rows).Perm (#{literal(ys)}.foldl accept rows)"
    prefix = xs.take(i)
    ids = [a[0], b[0]]
    alternates = [a[1], b[1]]
    free = ids.uniq.size == 2 && alternates.uniq.size == 2
    shield = prefix.any? { |x,y,_| ids.include?(x) && alternates.include?(y) }
    if free || shield
      lemma = free ? "swapAnywhere" : "shielded"
      proof = "example (rows : List Entry) : #{statement} := " \
              "#{lemma} #{literal(prefix)} #{literal(xs.drop(i + 2))} #{entry(a)} #{entry(b)} (by decide) rows"
      status = :preserved_for_all_initial_tables
    else
      # Block each earlier contender on its other index. Fresh numbers
      # exceed every source literal and remain within signed 32-bit range.
      blockers = prefix.filter_map do |x,y,_|
        if ids.include?(x)
          [nil, y]
        elsif alternates.include?(y)
          [x, nil]
        end
      end.uniq
      witness = blockers.each_with_index.map do |(x,y), index|
        fresh = 1_000_000_000 + index
        [x || fresh, y || fresh, 0]
      end
      table = literal(witness)
      proof = <<~LEAN
        example : ¬ #{statement.gsub('rows', "(#{literal(witness.reverse)}.foldl accept [])")} := by
          have valid : admissible #{table} := by unfold admissible inRange; decide
          have setup : #{literal(witness.reverse)}.foldl accept [] = #{table} := buildTable _ valid
          rw [setup]
          decide
      LEAN
      status = witness.empty? ? :changed_on_empty_table : :changed_on_witness
    end
    inputs = [xs, ys].map do |entries|
      "example : ∀ x ∈ #{literal(entries)}, inRange x := by unfold inRange; decide"
    end
    SelectorReplay.verify(["import Outbox", "open Sigfactory.Outbox", *inputs, proof])
    yield witness if block_given? && witness
    status
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: batch_diff.rb BEFORE.rb AFTER.rb [schema.rb]" unless [2, 3].include?(ARGV.size)
  schema = File.read(ARGV.pop) if ARGV.size == 3
  verdict = BatchDiff.classify(*ARGV.map { File.read(_1) }, schema: schema) do |rows|
    puts "Insert from empty (id, alternate, payload) #{rows.reverse.inspect}"
  end
  puts "Stored rows under the two-index model: #{verdict}"
  exit(verdict == :preserved_for_all_initial_tables ? 0 : 1)
end
