# The library side, asked of the pure classes: a text that sends the name :load which another text gives.
# Each row: [name, texts of the library, expression that must call Page.load]. Ruby runs the texts, and the answer is what LibraryCalls gives.
require "sigfactory/library_calls"; require "sigfactory/library_values"; require "set"
L = Sigfactory::LibraryCalls; V = Sigfactory::LibraryValues
A0 = "module Actions\n  def self.default = :load\n  def self.args = [:load, 1]\n  def self.all = [:load]\nend\n"
ROWS = [
  ["control a.b", [A0, "def lgo(x) = x.send(Actions.default, :rows)"]],
  ["control const", ["module K1; VIA = :load; end", "def lgo(x) = x.send(K1::VIA, :rows)"]],
  ["newline after the paren", [A0, "def lgo(x)\n  x.send(\n    Actions.default,\n    :rows\n  )\nend"]],
  ["parentheses", [A0, "def lgo(x) = x.send((Actions.default), :rows)"]],
  ["or", [A0, "def lgo(x) = x.send(nil || Actions.default, :rows)"]],
  ["ternary", [A0, "def lgo(x) = x.send(x ? Actions.default : :size, :rows)"]],
  ["interpolated", [A0, "def lgo(x) = x.send(\"\#{Actions.default}\", :rows)"]],
  ["splat", [A0, "def lgo(x) = x.send(*Actions.args)"]],
  ["block argument", [A0, "def lgo(x) = [x].map(&Actions.default)"]],
  ["block argument chain", [A0, "def lgo(x) = [x].map(&Actions.all.first)"]],
  ["to_proc", [A0, "def lgo(x) = Actions.default.to_proc.call(x)"]],
  ["chain to_proc", [A0, "def lgo(x) = Actions.all.first.to_proc.call(x)"]],
  ["fold", [A0, "def lgo(x) = [x, :rows].inject(Actions.default)"]],
  ["method object", [A0, "def lgo(x) = x.method(Actions.default).call(:rows)"]],
  ["chain", [A0, "def lgo(x) = x.send(Actions.all.first, :rows)"]],
  ["to_sym", [A0, "def lgo(x) = x.public_send(Actions.default.to_s.to_sym, :rows)"]],
  ["safe navigation", [A0, "def lgo(x) = x&.send(Actions&.default, :rows)"]],
  ["global index", ["$via_a = [:load]", "def lgo(x) = x.send($via_a[0], :rows)"]],
  ["global call", ["$via_b = { a: :load }", "def lgo(x) = x.send($via_b.fetch(:a), :rows)"]],
  ["class variable", ["class Kv; @@via = { a: :load }; end", "class Kv; def lgo(x) = x.send(@@via.fetch(:a), :rows); end\ndef lgo(x) = Kv.new.lgo(x)"]],
  ["class variable answered", ["class Kw; @@via = Struct.new(:name).new(:load); end", "class Kw; def lgo(x) = x.send(@@via.name, :rows); end\ndef lgo(x) = Kw.new.lgo(x)"]],
  ["const_get", ["module K2; VIA = :load; end", "def lgo(x) = x.send(K2.const_get(:VIA), :rows)"]],
  ["const_get by a computed name", ["module K3; VIA = :load; end", "def lgo(x, n = \"VI\") = x.send(K3.const_get(n + \"A\"), :rows)"]],
  ["class_variable_get", ["class K4; @@via = :load; end", "def lgo(x) = x.send(K4.class_variable_get(:@@via), :rows)"]],
  ["alias of a global, new to old", ["$old_a = :load", "alias $new_a $old_a", "def lgo(x) = x.send($new_a, :rows)"]],
  ["alias of a global, written by the new name", ["alias $new_b $old_b", "$new_b = :load", "def lgo(x) = x.send($old_b, :rows)"]],
  ["alias in one text, written by the new name", ["alias $new_c $old_c\n$new_c = :load\n", "def lgo(x) = x.send($old_c, :rows)"]],
  ["pattern of a list", ["module K5; VIA = [:load]; end", "def lgo(x)\n  K5::VIA => [name]\n  x.send(name, :rows)\nend"]],
  ["pattern of a hash", ["module K6; VIA = { a: :load }; end", "def lgo(x)\n  K6::VIA => { a: }\n  x.send(a, :rows)\nend"]],
  ["case in", ["module K7; VIA = { a: :load }; end", "def lgo(x)\n  case K7::VIA\n  in { a: Symbol => name } then x.send(name, :rows)\n  end\nend"]],
  ["case in, a rest", ["module K8; VIA = [1, :load]; end", "def lgo(x)\n  case K8::VIA\n  in [1, *names] then x.send(names.first, :rows)\n  end\nend"]],
  ["in as a predicate", ["module K9; VIA = [:load]; end", "def lgo(x)\n  x.send(name, :rows) if K9::VIA in [name]\nend"]],
  ["case in, a method's answer", [A0, "def lgo(x)\n  case Actions.all\n  in [name] then x.send(name, :rows)\n  end\nend"]],
  ["a local of an answer", [A0, "def lgo(x)\n  name = Actions.default\n  x.send(name, :rows)\nend"]],
  ["each of an answer", [A0, "def lgo(x) = Actions.all.each { |name| x.send(name, :rows) }"]],
  ["a multiple write of a constant", ["module Ka; VIA = [:load, 1]; end", "def lgo(x)\n  name, _ = Ka::VIA\n  x.send(name, :rows)\nend"]],
  ["a constant's op write", ["module Kb; VIA ||= :load; end", "def lgo(x) = x.send(Kb::VIA, :rows)"]],
  ["a lambda in a constant", ["module Kc; VIA = -> { :load }; end", "def lgo(x) = x.send(Kc::VIA.call, :rows)"]],
  ["a lambda in a constant, .()", ["module Kd; VIA = -> { :load }; end", "def lgo(x) = x.send(Kd::VIA.(), :rows)"]],
  ["a constant's method with ::", [A0, "def lgo(x) = x.send(Actions::default, :rows)"]],
  ["a tab", [A0, "def lgo(x) = x.send(\tActions.default, :rows)"]],
  ["const_missing-like autoload name", ["module Ke; VIA = :load; end", "def lgo(x) = x.send(Object.const_get(\"Ke::VIA\"), :rows)"]],
  ["constants list", ["module Kf; VIA = :load; end", "def lgo(x) = x.send(Kf.const_get(Kf.constants.first), :rows)"]],
  ["const_get on a next line", ["module Kg; VIA = :load; end", "def lgo(x)\n  x.send(\n    Kg.const_get(:VIA), :rows)\nend"]],
  ["global_variables eval", ["$via_c = :load", "def lgo(x) = x.send(eval(\"$via_c\"), :rows)"]],
  ["if statement value", ["module Kh; VIA = :load; end", "def lgo(x) = x.send((x ? Kh::VIA : :size), :rows)"]],
  ["rescue into", ["module Ki; VIA = :load; end", "def lgo(x) = x.send(begin; Ki::VIA; end, :rows)"]],
]
names = { "load" => ["Page"] }
class Page; class << self; def load(*a) = $got = a; def size(*) = nil; end; end
ROWS.each do |name, texts|
  $got = nil
  begin
    texts.each { |t| eval(t, TOPLEVEL_BINDING) }
    lgo(Page)
  rescue StandardError, SyntaxError => e
    $got = "raised #{e.message[0, 60]}"
  end
  sends = L::SENDS | L.renames(texts)
  values = V.of(texts, names.keys)
  about = L.about(values)
  got = texts.flat_map { |t| L.in(t, names, Set["Object"], sends, values, about).fetch("load", []) }.uniq
  puts "#{got.empty? && $got.is_a?(Array) ? "MISS" : "seen"}  #{name}: ruby #{$got.inspect} answer #{got.inspect}"
end
