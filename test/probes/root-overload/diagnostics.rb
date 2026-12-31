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
end
