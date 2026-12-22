# frozen_string_literal: true

# Run with bin/probe and SIGFACTORY_GROWING_COLLECTIONS off and on.
# The ordinary count is 2. Each override changes only this array's count.
# Ask for total so a second def named count does not hide the effect.
CASES = {
  control: "",
  receiver: 'def ITEMS.count = "x"',
  singleton: 'class << ITEMS; def count = "x"; end',
  extension: 'module Loud; def count = "x"; end; ITEMS.extend(Loud)',
  definition: 'ITEMS.define_singleton_method(:count) { "x" }'
}.map do |name, extra|
  source = <<~SRC
    class Box
      def initialize
        @xs = [1]
      end
      def fill
        @xs << "a"
        nil
      end
      def total = @xs.count
      def contents = @xs
    end
    B = Box.new
    ITEMS = B.contents
    #{extra}
  SRC
  [name.to_s, source, "B.fill; B.total", "Box#total"]
end.freeze
