# frozen_string_literal: true

# A possible Integer result from cost cannot get past these statements
# as an Integer. Only a String reaches the caller.
module RootOverload
  STEPS = [
    "raise unless n.is_a?(String)",
    "next 'x' if n.is_a?(Integer)",
    "n.upcase!",
    "n.strip!",
    "n.replace('x')",
    "n << 'x'"
  ].freeze

  GUARDED = STEPS.map { |step| "n = Basket.cost(Basket.input); #{step}; n" }
  BODIES = [
    *GUARDED,
    "Basket.cost(Basket.input).tap { |n| raise unless n.is_a?(String) }.freeze",
    "begin; #{GUARDED[0]}; end.freeze",
    "Basket.keep((#{GUARDED[1]}))",
    "Basket.keep(begin; #{GUARDED[1]}; end)",
    "(#{GUARDED[2]}).dup"
  ].freeze
end
