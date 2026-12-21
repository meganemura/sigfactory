# frozen_string_literal: true

require "action_controller"
require_relative "../lean/selector_replay"

keys = %w[x y x(1i) x(2f)]
values = [nil, false, "book", 7]
tokens = { nil => 0, added: 1, false => 2, "book" => 3, 7 => 4 }
filters = [[], [0], [1], [0, 1], [1, 0], [0, 1, 0], [2, 0], [0, 2], [3, 2, 0]]
lines = ["import PermitPairs", "open Sigfactory.PermitPairs Sigfactory.StrongParameters",
         "def names (k : Nat) : List Nat := #{keys.map(&:codepoints).inspect}[k]?.getD []",
         "def kind (ks : List Nat) (k : Nat) : Input := if k ∈ ks then " \
         "[Input.null, .falseValue, .text, .number][k]?.getD .missing else .missing",
         "def token (k : Nat) := [0,2,3,4][k]?.getD 0"]
count = 0
comparisons = 0
[[0, 1], [1, 0], [3, 1, 2, 0], [2, 3, 1], [2, 1, 0, 3]].each do |input|
  params = ActionController::Parameters.new(input.to_h { |i| [keys[i], values[i]] })
  [0, 1, 2].each do |key|
    outputs = filters.map do |ids|
      out = params.permit(*keys.values_at(*ids)).merge(keys[key].to_sym => :added)
      rows = []
      out.each_pair { |k, v| rows << [keys.index(k), tokens.fetch(v)] }
      expected = rows.map { |i, t| "(#{i}, some #{t})" }.join(",")
      lines << "#guard pairs names (kind #{input}) token #{input} #{key} 0 #{ids} == [#{expected}]"
      count += 1
      rows
    end
    outputs.combination(2) do |a, b|
      raise unless (a == b) == (a.map(&:first) == b.map(&:first))
      comparisons += 1
    end
  end
end
SelectorReplay.verify(lines)
puts "#{ActionPack::VERSION::STRING}: #{count} pair sequences and #{comparisons} comparisons passed"
