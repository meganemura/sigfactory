# frozen_string_literal: true

require_relative "count"

counts = Hash.new(0)
compare('"雪".strip.strip; "x"&.strip', counts)
raise counts.inspect unless counts.values_at(:prism, :translated, :shared_line, :shared_start,
                                              :shared_selector, :byte_difference, :different_files) == [3, 3, 2, 1, 0, 3, 0]

counts = Hash.new(0)
compare(%Q{["x".unpack1("m"), 1.unpack1("m")]\n"x"\n  .unpack1("m")}, counts)
raise counts.inspect unless counts.values_at(:prism, :translated, :shared_line, :shared_selector, :different_files) == [3, 3, 1, 0, 0]

counts = Hash.new(0)
compare("self.value ||= 1", counts)
raise counts.inspect unless counts.values_at(:prism, :translated, :only_translated, :different_files) == [0, 1, 1, 1]
