# frozen_string_literal: true

require "action_controller"
require_relative "../lean/selector_replay"

keys = %w[x y x(1i) x(2f)]
lines = ["import PermitOrder", "open Sigfactory.PermitOrder",
         "def names (k : Nat) : List Nat := #{keys.map(&:codepoints).inspect}[k]?.getD []"]
filters = [[], [0], [1], [0, 1], [1, 0], [0, 1, 0], [2, 0], [0, 2], [3, 2, 0]]
count = 0
order_only = 0
hidden = 0
[[0, 1], [1, 0], [3, 1, 2, 0], [2, 3, 1], [2, 1, 0, 3]].each do |input|
  params = ActionController::Parameters.new(keys.values_at(*input).to_h { |name| [name, nil] })
  [0, 1, 2].each do |target|
    outcomes = filters.map do |ids|
      before = params.permit(*keys.values_at(*ids))
      after = before.merge(keys[target].to_sym => :added)
      observed = after.keys.map { |name| keys.index(name) }
      lines << "#guard write (order names #{input} #{ids}) #{target} == #{observed}"
      count += 1
      [before.keys, after]
    end
    outcomes.combination(2) do |(a, left), (b, right)|
      order_only += 1 if left.to_h == right.to_h && left.keys != right.keys
      hidden += 1 if a != b && left.keys == right.keys
    end
  end
end
SelectorReplay.verify(lines)
puts "#{ActionPack::VERSION::STRING}: #{count} outputs, #{order_only} order-only pairs, #{hidden} hidden"
