# frozen_string_literal: true

# If there is no element for z, the first trailing target still receives x.
CASES = ["*, y, z = [x]", "a, *, y, z = [1, x]", "a, *rest, y, z = [1, x]", "*, y, z = [*[], x]",
         "*, y, z, w = [x, 1]", "*, y, z = [x, 2]", "a, *rest, y, z = [0, 1, x, 2]",
         "*, y, z, w = [x]", "a, *, y, z, w = [1, x]", "a, b, *, y, z = [1, 2, x]",
         "*, y, z = [2, x]", "a, *, y, z = [1, 2, x]"].product(
  ["y&.to_s and return 0; x", "x&.to_s and return 0; y"]
).map do |copy, body|
  ["#{copy}; #{body}", "class Q; def get; x = [1].find { false }; #{copy}; #{body}; end; end", "Q.new.get"]
end
