# frozen_string_literal: true

require "action_controller"
require_relative "../lean/selector_replay"

keys = %w[x y controller z]
lines = ["import PermitPolicy", "open Sigfactory.PermitPolicy Sigfactory.StrongParameters",
         "def names (k : Nat) : List Nat := #{keys.map(&:codepoints).inspect}[k]?.getD []",
         "def kind (xs : List Nat) (i : Nat) := if i ∈ xs then (if i == 3 then Input.array else Input.null) else Input.missing"]
klass = ActionController::Parameters
prior = klass.action_on_unpermitted_parameters
counts = Hash.new(0)
begin
  [false, :raise].each do |policy|
    klass.action_on_unpermitted_parameters = policy
    [[0, 1, 2], [2, 1, 0], [3, 1, 0, 2]].each do |input|
      params = klass.new(input.to_h { |i| [keys[i], i == 3 ? [1] : nil] })
      [[], [0], [1], [0, 1], [1, 0], [2, 0, 1, 3]].each do |fs|
        begin
          result = params.permit(*keys.values_at(*fs)).merge(x: :added)
          rows = result.keys.map { |k| "(#{keys.index(k)}, some #{result[k].nil? ? 0 : 1})" }
          expected = "Sum.inr [#{rows.join(',')}]"
          counts[:normal] += 1
        rescue ActionController::UnpermittedParameters => e
          expected = "Sum.inl #{e.params.map { |k| keys.index(k) }}"
          counts[:raised] += 1
        end
        lines << "#guard outcome names (kind #{input}) (fun _ => 0) #{input - [3]} #{input} [2] 0 0 #{!!policy} #{fs} == #{expected}"
      end
    end
  end
ensure
  klass.action_on_unpermitted_parameters = prior
end
SelectorReplay.verify(lines)
puts "#{ActionPack::VERSION::STRING} #{counts.inspect}"
