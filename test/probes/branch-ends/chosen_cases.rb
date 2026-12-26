# frozen_string_literal: true

# One branch ends with a literal and the other with a call whose overload an
# untyped value chose. The checker takes the first overload, which gives the
# class of the literal, and the call gives another.
sig = "class P\n  def load: (::Integer) -> ::Integer | (untyped) -> ::String\nend\n"
lib = "class P\n  def load(n) = n.is_a?(Integer) ? 1 : \"a\"\nend\n"
go = ->(name, body, run) { [name, { "probe.rb" => "require_relative 'p_load'\nclass Q\n  def get(x)\n    #{body}\n  end\nend\n", "p_load.rb" => lib, "sig/p.rbs" => sig }, run] }
CASES = [
  go.("CE1 if", "x.nil? ? 1 : P.new.load(x)", "Q.new.get('x')"),
  go.("CE2 else", "x == 'x' ? P.new.load(x) : 1", "Q.new.get('x')"),
  go.("CE3 case", "case x\n    when 1 then 1\n    when 2 then 2\n    else P.new.load(x)\n    end", "Q.new.get('x')"),
  go.("CE4 when", "case x\n    when 'x' then P.new.load(x)\n    else 2\n    end", "Q.new.get('x')"),
  go.("CE5 a local first", "value = x\n    value.nil? ? 1 : P.new.load(value)", "Q.new.get('x')"),
  go.("CE6 control: literals alone", "P.new.load(x)\n    x.nil? ? 1 : 2", "Q.new.get('x')")
].freeze
