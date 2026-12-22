# frozen_string_literal: true

# Run bin/probe with ordinary body inference. No collection writes or growing switch.
# The constant holds the same mutable object as the instance variable.

CASES = { array: "[1]", hash: "{a: 1}", string: '+"a"' }.flat_map do |type, literal|
  { control: "", receiver: 'def ITEMS.size = "x"', singleton: 'class << ITEMS; def size = "x"; end' }.map do |kind, change|
    src = <<~SRC
      class Box
        def initialize
          @xs = #{literal}
        end
        def total = @xs.size
        def contents = @xs
      end
      B = Box.new
      ITEMS = B.contents
      #{change}
    SRC
    ["#{type}_#{kind}", src, "B.total", "Box#total"]
  end
end.freeze
