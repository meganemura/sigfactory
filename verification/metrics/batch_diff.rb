# frozen_string_literal: true

require "prism"
require_relative "../lean/selector_replay"

# Only fixed syntax and bounded decimal integers reach Lean.
module BatchDiff
  extend self

  def extract(source)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    call = tree.value.statements.body.first
    return unless call.is_a?(Prism::CallNode) && call.name == :insert_all && call.call_operator == "."
    return unless call.receiver.is_a?(Prism::ConstantReadNode) && !call.block
    return unless call.arguments&.arguments&.one?
    array = call.arguments.arguments.first
    return unless array.is_a?(Prism::ArrayNode) && array.elements.size.between?(2, 24)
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

  def classify(left, right)
    owner, xs = extract(left)
    other, ys = extract(right)
    return :unsupported unless xs && ys && owner == other && xs.size == ys.size
    changed = xs.each_index.reject { xs[_1] == ys[_1] }
    i = changed.first
    return :unsupported unless i && changed == [i, i + 1] && xs[i, 2].reverse == ys[i, 2]
    a, b = xs[i, 2]
    statement = "(#{literal(xs)}.foldl accept rows).Perm (#{literal(ys)}.foldl accept rows)"
    if a[0] != b[0] && a[1] != b[1]
      proof = "example (rows : List Entry) : #{statement} := " \
              "swapAnywhere #{literal(xs.take(i))} #{literal(xs.drop(i + 2))} #{entry(a)} #{entry(b)} (by decide) rows"
      status = :preserved_for_all_initial_tables
    else
      # Only claim a difference when both contenders reach the empty-table swap.
      return :unverified if xs.take(i).any? { |r| [a,b].any? { |s| r[0] == s[0] || r[1] == s[1] } }
      proof = "example : ¬ #{statement.gsub('rows', '[]')} := by decide"
      status = :changed_on_empty_table
    end
    SelectorReplay.verify(["import Outbox", "open Sigfactory.Outbox", proof])
    status
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: batch_diff.rb BEFORE.rb AFTER.rb" unless ARGV.size == 2
  verdict = BatchDiff.classify(*ARGV.map { File.read(_1) })
  puts "Stored rows under the two-index model: #{verdict}"
  exit(verdict == :preserved_for_all_initial_tables ? 0 : 1)
end
