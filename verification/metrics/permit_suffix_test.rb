# frozen_string_literal: true

require "action_controller"
require_relative "../lean/selector_replay"

lines = ["import PermitSuffix", "open Sigfactory.PermitSuffix Sigfactory.PermitTransfer",
         "def keep (base key : Name) := " \
         "let names := fun i : Nat => if i == 0 then base else key; " \
         "let idx := if base == key then 0 else 1; " \
         "((permit [0] (parent names [0]) (fun _ => .text) (fun _ => 1)).fields idx).isSome"]
tails = ["", "()", "(0)", "(007i)", "(2f)", "(3I)", "(4ff)", "(-1)", "(１)", "(١)",
         "(1)\n", "(1)(2)", "(1i)z", " (1)", "(1.0)", "(2\n)", "(12)", "(1i)", "(1f)"]
count = 0
["x", "x(1)", "日付", "a\nb"].product(tails).each do |base, tail|
  key = base + tail
  input = ActionController::Parameters.new(key => "ok")
  expected = input.permit(base).key?(key)
  lines << "#guard keep #{base.codepoints} #{key.codepoints} == #{expected}"
  count += 1
end
SelectorReplay.verify(lines)
puts "#{count} keys matched Action Pack #{ActionPack::VERSION::STRING}"
