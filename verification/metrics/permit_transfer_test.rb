# frozen_string_literal: true

require "action_controller"
require_relative "../lean/selector_replay"

def forward(p)
  p.merge(mark: :added)
end

lines = ["import PermitTransfer", "open Sigfactory.PermitTransfer Sigfactory.ParametersMerge",
         "def checkTransfer (kind : Sigfactory.StrongParameters.Input) (token : Nat) " \
         "(parent : Option Nat) (filters : List Nat) (expected : Option Nat) := " \
         "(call [permit filters (fun i => if i == 0 then parent else none) (fun i => if i == 0 then kind else .missing) (fun _ => token)] 1 0).any " \
         "fun p => p.permitted && p.fields 0 == expected && p.fields 1 == some 1"]
count = 0
values = { null: nil, falseValue: false, blankText: "", text: "ok", array: [1], mapping: { a: 1 } }
%w[x x(1) x(2i) x(3f) x(4z) x() x(1)z].each do |name|
  parent = name.match?(/\Ax\([0-9]+[if]?\)\z/) ? "(some 2)" : "none"
  values.each_with_index do |(kind, value), token|
    token += 1 unless token.zero? # reserve 1 for :added
    [[], [:x], [name.to_sym]].each do |keys|
      input = ActionController::Parameters.new(data: { name => value }).require(:data)
      result = forward(input.permit(*keys))
      raise unless result.permitted? && result[:mark] == :added
      raise if result.key?(name) && result[name] != value
      expected = result.key?(name) ? "(some #{token})" : "none"
      filters = keys.map { |k| k.to_s == name ? 0 : 2 }
      lines << "#guard checkTransfer .#{kind} #{token} #{parent} #{filters} #{expected}"
      count += 1
    end
  end
end
SelectorReplay.verify(lines)
puts "#{count} paths passed on Action Pack #{ActionPack::VERSION::STRING}"
