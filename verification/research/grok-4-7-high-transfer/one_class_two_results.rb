# frozen_string_literal: true

# The argument class is String, or Array. The result class still changes.

p ["", "a"].map { |s| [s.class, s.empty?.class] }
p [[1].first.class, [].first.class]
