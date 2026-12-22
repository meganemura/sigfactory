# frozen_string_literal: true

# Run ruby PATH to observe every value. Compare bin/probe PATH with
# bin/probe --env SIGFACTORY_GROWING_COLLECTIONS=1 PATH.
CASES = {
  control: "",
  alias_of_array: 'List = Array; class List; def change; def self.count = "x"; end; end; B.contents.change',
  alias_open: 'List = Array; class List; def change; class << self; def count = "x"; end; end; end; B.contents.change',
  other_namespace: 'module Other; class Items; end; end; Object.const_set(:Items, B.contents); class << Items; def count = "x"; end',
  receiver: 'module Other; class Items; end; end; Object.const_set(:Items, B.contents); def Items.count = "x"',
  computed: 'module Other; class Items; end; end; Object.const_set(["It", "ems"].join, B.contents); class << Items; def count = "x"; end'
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
    #{extra}
  SRC
  [name.to_s, source, "B.fill; B.total", "Box#total"]
end

if $PROGRAM_NAME == __FILE__
  CASES.each do |name, source, expression, _|
    pid = fork do
      eval(source)
      value = eval(expression)
      abort name unless value == (name == "control" ? 2 : "x")
      p [name, value]
    end
    abort name unless Process.wait2(pid).last.success?
  end
end
