# frozen_string_literal: true

# A second method uses the result of size. Integer and String both answer
# succ, so a call that succeeds can still return a different type.
# frozen_string_literal: true

# Run bin/probe with ordinary body inference. No collection writes or growing switch.
# The constant holds the same mutable object as the instance variable.

CASES = { string: '+"a"' }.flat_map do |type, literal|
  { control: "", receiver: 'def ITEMS.size = "x"', singleton: 'class << ITEMS; def size = "x"; end' }.map do |kind, change|
    src = <<~SRC
      class Box
        def initialize
          @xs = #{literal}
        end
        def total = @xs.size
        def next_total = total.succ
        def contents = @xs
      end
      B = Box.new
      ITEMS = B.contents
      #{change}
    SRC
    ["#{type}_#{kind}", src, "B.next_total", "Box#next_total"]
  end
end.freeze
