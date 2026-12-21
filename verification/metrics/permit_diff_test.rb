# frozen_string_literal: true

require "action_controller"
require_relative "../lean/selector_replay"

lines = ["import PermitDiff", "open Sigfactory.PermitDiff",
         "def names (i : Nat) := if i == 0 then [120] else [120,40,49,105,41]",
         "def changes (kind : Sigfactory.StrongParameters.Input) (token key i : Nat) (a b : List Nat) := " \
         "let d := fun (o : Option Nat → Nat) => diff names (fun j => if j == i then kind else .missing) (fun _ => token) key (.text i) o a b; " \
         "[d (fun c => if c.isSome then 1 else 0), d (fun c => c.getD 0), " \
         "d (fun c => if c.getD 0 != 0 && c.getD 0 != 2 then 1 else 0)]"]
keys = ["x", "x(1i)"]
filters = [[], [0], [1], [0, 1]]
counts = [0, 0, 0]
cases = 0
{ null: [nil, 0], falseValue: [false, 2], text: ["ok", 3], array: [[1], 4] }.each do |kind, (value, token)|
  keys.each_index do |i|
    keys.each_index do |key|
      filters.product(filters).each do |a, b|
        before, after = [a, b].map do |ids|
          params = ActionController::Parameters.new(keys[i] => value)
          out = params.permit(*keys.values_at(*ids)).merge(keys[key].to_sym => :added)
          [out.key?(keys[i]), out[keys[i]], !!out[keys[i]]]
        end
        observed = before.zip(after).map { |x, y| x != y }
        observed.each_with_index { |v, j| counts[j] += 1 if v }
        lines << "#guard changes .#{kind} #{token} #{key} #{i} #{a} #{b} == #{observed}"
        cases += 1
      end
    end
  end
end
# Per-key equality alone cannot certify iteration order.
pair = ActionController::Parameters.new(x: nil, y: 1)
left = pair.permit(:x, :y).merge(z: :added)
right = pair.permit(:y, :x).merge(z: :added)
raise unless left.to_h == right.to_h && left.keys != right.keys

SelectorReplay.verify(lines)
puts "#{cases} comparisons on #{ActionPack::VERSION::STRING}, presence/value/truthiness changes #{counts.inspect}"
