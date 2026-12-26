# frozen_string_literal: true

# The guard and the last read can refer to the same value by either name.
CASES = ["y = (x)", "y = ((x))", "y = (z = x)", "y = z = (x)", "y, = [x]", "_, y = nil, x",
         "(y, _), = [[x, 2]]", "y, z = (x), 1", "y = (1; x)", "@a = x; y = @a"].product(
  ["y&.to_s and return 0; x", "x&.to_s and return 0; y", "x&.to_s and return 0; 2"]
).map do |copy, body|
  ["#{copy}; #{body}", "class Q; def get; x = [1].find { false }; #{copy}; #{body}; end; end", "Q.new.get"]
end
