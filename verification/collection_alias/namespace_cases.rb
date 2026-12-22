# frozen_string_literal: true

# Set SPLIT_ALIAS=1 to put the change in a file without the new call.
# Only the last three calls reach the replacement. A known top-level
# module says nothing about the same spelling in a nested scope.
CASES = {
  module_object: 'module Items; end; class << Items; def size = "x"; end',
  class_object: 'class Items; end; def Items.size = "x"',
  absolute: 'module Items; end; module A; Items = B.contents; class << ::Items; def size = "x"; end; end',
  relative: 'module Items; end; module A; Items = B.contents; class << Items; def size = "x"; end; end',
  qualified: 'module Items; end; module A; Items = B.contents; end; class << A::Items; def size = "x"; end',
  rebound: 'module Items; end; B.contents.instance_eval { class << self; def size = "x"; end }'
}.map do |name, change|
  source = <<~SRC
    class Box
      def initialize
        @xs = +"a"
      end
      def total = @xs.size
      def contents = @xs
    end
    B = Box.new
  SRC
  files = ENV["SPLIT_ALIAS"] == "1" ? { "box.rb" => source, "change.rb" => change + "\n" } : source + change + "\n"
  [name.to_s, files, "B.total", "Box#total"]
end.freeze
