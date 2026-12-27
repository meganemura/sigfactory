J = "require \"json\"\n"; BAD = "JSON.parse('1')"
sig = ->(more = "", head = "class Desk", body = "  def self?.label: (String x) -> String\n") { "#{head}\n#{body}end\n#{more}" }
both = "class Desk\n  def self.label(x) = \"c\#{x.size}\"\n  def label(x) = \"i\#{x.upcase}\"\nend\n"
go = "class Go\n  def run: () -> untyped\nend\n"
P = "x of Desk.label"; I = "x of Desk#label"
hit = "$l = []; class Desk; class << self; prepend(Module.new { def label(x) = ($l << [:c, x.class]; 'a') }); end; prepend(Module.new { def label(x) = ($l << [:i, x.class]; 'a') }); end;"
h = ->(call, side) { "#{hit} #{call}; $l.include?([:#{side}, Integer])" }
FORMS = [
  ["class call", J + both + "class Go; def run = Desk.label(#{BAD}); end\n", sig[go], P, h["Go.new.run", "c"]],
  ["object call", J + both + "class Go; def run = Desk.new.label(#{BAD}); end\n", sig[go], I, h["Go.new.run", "i"]],
  ["both calls", J + both + "class Go; def run\n Desk.new.label(#{BAD})\n Desk.label(#{BAD})\n end; end\n", sig[go], P, h["Go.new.run", "c"]],
  ["below", J + both + "class Sub < Desk; end\nclass Go; def run = Sub.label(#{BAD}); end\n", sig["class Sub < Desk\nend\n" + go], P, h["Go.new.run", "c"]],
  ["on self, class", J + both + "class Desk; def self.go = label(#{BAD}); end\n", sig["", "class Desk", "  def self?.label: (String x) -> String\n  def self.go: () -> untyped\n"], P, h["Desk.go", "c"]],
  ["on self., class", J + both + "class Desk; def self.go = self.label(#{BAD}); end\n", sig["", "class Desk", "  def self?.label: (String x) -> String\n  def self.go: () -> untyped\n"], P, h["Desk.go", "c"]],
  ["on self, object", J + both + "class Desk; def go = label(#{BAD}); end\n", sig["", "class Desk", "  def self?.label: (String x) -> String\n  def go: () -> untyped\n"], I, h["Desk.new.go", "i"]],
  ["self.class", J + both + "class Desk; def go = self.class.label(#{BAD}); end\n", sig["", "class Desk", "  def self?.label: (String x) -> String\n  def go: () -> untyped\n"], P, h["Desk.new.go", "c"]],
  ["in a list", J + both + "class Sub < Desk; end\nclass Go; def run = [Desk, Sub].each { |k| k.label(#{BAD}) }; end\n", sig["class Sub < Desk\nend\n" + go], P, h["Go.new.run", "c"]],
  ["class or object", J + both + "class Go; def run = [Desk, Desk.new].each { |k| k.label(#{BAD}) }; end\n", sig[go], P, h["Go.new.run", "c"]],
  ["class or object, object", J + both + "class Go; def run = [Desk, Desk.new].each { |k| k.label(#{BAD}) }; end\n", sig[go], I, h["Go.new.run", "i"]],
  ["safe", J + both + "class Go; def run = Desk&.label(#{BAD}); end\n", sig[go], P, h["Go.new.run", "c"]],
  ["kept in a constant", J + both + "class Go; KIND = Desk; def run = KIND.label(#{BAD}); end\n", sig["class Go\n  KIND: singleton(Desk)\n  def run: () -> untyped\nend\n"], P, h["Go.new.run", "c"]],
  ["handed", J + both + "class Go; def run = go(Desk); def go(k) = k.label(#{BAD}); end\n", sig["class Go\n  def run: () -> untyped\n  def go: (singleton(Desk) k) -> untyped\nend\n"], P, h["Go.new.run", "c"]],
  ["handed, maybe nil", J + both + "class Go; def run = go(Desk); def go(k) = k&.label(#{BAD}); end\n", sig["class Go\n  def run: () -> untyped\n  def go: (singleton(Desk)? k) -> untyped\nend\n"], P, h["Go.new.run", "c"]],
  ["class << self", J + "class Desk\n class << self\n def label(x) = x.size.to_s\n end\n def label(x) = x.upcase\nend\nclass Go; def run = Desk.label(#{BAD}); end\n", sig[go], P, h["Go.new.run", "c"]],
  ["module_function", J + "module Desk\n module_function\n def label(x) = x.to_s\nend\nclass Go; def run = Desk.label(#{BAD}); end\n", sig[go, "module Desk"], P, "x = nil; class << Desk; prepend(Module.new { def label(x) = ($l = x; '') }); end; Go.new.run; !$l.is_a?(String)"],
  ["module_function, included", J + "module Desk\n module_function\n def label(x) = x.to_s\nend\nclass Go; include Desk; def run = label(#{BAD}); end\n", sig["class Go\n  include Desk\n  def run: () -> untyped\nend\n", "module Desk"], I, "$l = nil; class Go; def label(x) = ($l = x; ''); end; Go.new.run; !$l.is_a?(String)"],
  ["extend self", J + "module Desk\n extend self\n def label(x) = x.to_s\nend\nclass Go; def run = Desk.label(#{BAD}); end\n", sig[go, "module Desk"], P, "true"],
  ["class only", J + "class Desk\n  def self.label(x) = x.to_s\nend\nclass Go; def run = Desk.label(#{BAD}); end\n", sig[go], P, "true"],
  ["result, class", J + "class Desk\n def self.label(x) = #{BAD}\n def label(x) = x.upcase\nend\n", sig[], "the result of Desk.label", "!Desk.label('a').is_a?(String)"],
  ["result, object", J + "class Desk\n def self.label(x) = x.upcase\n def label(x) = #{BAD}\nend\n", sig[], "the result of Desk#label", "!Desk.new.label('a').is_a?(String)"],
  ["default, class", J + "class Desk\n def self.label(x = #{BAD}) = x.size.to_s\n def label(x = 'a') = x.upcase\nend\n", sig["", "class Desk", "  def self?.label: (?String x) -> String\n"], P, "true"],
  ["default, object", J + "class Desk\n def self.label(x = 'a') = x.size.to_s\n def label(x = #{BAD}) = x.upcase\nend\n", sig["", "class Desk", "  def self?.label: (?String x) -> String\n"], I, "true"],
  ["keyword, class", J + "class Desk\n def self.label(k:) = k.size.to_s\n def label(k:) = k.upcase\nend\nclass Go; def run = Desk.label(k: #{BAD}); end\n", sig[go, "class Desk", "  def self?.label: (k: String) -> String\n"], "k of Desk.label", "true"],
  ["rest, class", J + "class Desk\n def self.label(*k) = k.size.to_s\n def label(*k) = k.join\nend\nclass Go; def run = Desk.label(#{BAD}); end\n", sig[go, "class Desk", "  def self?.label: (*String k) -> String\n"], "*k of Desk.label", "true"],
  ["overloads", J + both + "class Go; def run = Desk.label(#{BAD}); end\n", sig[go, "class Desk", "  def self?.label: (String x) -> String | (Symbol x) -> String\n"], P, "true"],
  ["module below", J + "module Out\n#{both}end\nclass Go; def run = Out::Desk.label(#{BAD}); end\n", "module Out\n#{sig[]}end\n#{go}", "x of Out::Desk.label", "true"],
  ["control", both + "class Go; def run = Desk.label('a'); end\n", sig[go], P, h["Go.new.run", "c"]],
]
