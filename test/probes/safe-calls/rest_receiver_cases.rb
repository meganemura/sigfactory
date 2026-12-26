# frozen_string_literal: true

CASES = ["y, *rest = [x, 2]", "*, y = [2, x]", "_, *, y = [1, 2, x]", "y, * = [x, *[2]]", "*, y = [*[2], x]",
         "y = begin; x; end", "y = (x if true)", "y = (x unless false)", "y = true ? x : 2", "y = (false || x)",
         "y, *rest = [2, x]", "*, y = [x, 2]", "y = begin; x; 2; end"].product(
  ["y&.to_s and return 0; x", "x&.to_s and return 0; y"]
).map do |copy, body|
  ["#{copy}; #{body}", "class Q; def get; x = [1].find { false }; #{copy}; #{body}; end; end", "Q.new.get"]
end
