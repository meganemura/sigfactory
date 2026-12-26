# frozen_string_literal: true

# A call that passes a block and an untyped value, on a method whose overloads
# with a block return different types: the first one the checker takes is no
# surer than for a call with no block.
sig = "class P\n  def load: (::Integer) { () -> void } -> ::Integer | (untyped) { () -> void } -> ::String\n" \
      "  def same: (::Integer) { () -> void } -> ::Integer | (untyped) { () -> void } -> ::Integer | (untyped) -> ::String\nend\n"
lib = "class P\n  def load(n) = n.is_a?(Integer) ? 1 : \"a\"\n  def same(n) = block_given? ? 1 : \"a\"\nend\n"
go = ->(name, body) { [name, { "probe.rb" => "require_relative 'p_load'\nclass Q\n  def get(x)\n    #{body}\n  end\nend\n", "p_load.rb" => lib, "sig/p.rbs" => sig }, "Q.new.get('x')"] }
CASES = [
  go.("BC1 sure: same", "P.new.same(x) { 1 }"),
  go.("BC2 a block", "P.new.load(x) { 1 }"),
  go.("BC3 a local", "value = P.new.load(x) { 1 }\n    value"),
  go.("BC4 do", "P.new.load(x) do\n      1\n    end"),
  go.("BC5 numbered", "P.new.load(x) { _1 }"),
  go.("BC6 safe navigation", "P.new&.load(x) { 1 }"),
  go.("BC7 a list", "[P.new.load(x) { 1 }].first"),
  go.("BC8 a branch", "x.nil? ? 1 : P.new.load(x) { 1 }")
].freeze
