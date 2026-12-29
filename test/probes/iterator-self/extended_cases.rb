# frozen_string_literal: true

# One box takes a module that converts it to an array, so a block with two
# parameters takes the box apart, though the class shows no such method.
def self.near(title, parts: 'define_method([:to, :ary].join("_")) { [4.5, 9] }', make: "Box.new.extend(Parts)", walk: "@items.each { |item| @now = item; yield self }", params: "x, y", change: "@items << 2", between: "")
  text = <<~CODE
    module Parts
      #{parts}
    end
    class Box
      def initialize
        @items = [1]
        #{change}
      end
      def visit
        #{walk}
      end
    end
    class Depot
      def first
        box = #{make}
        #{between}
        box.visit { |#{params}| return x }
        nil
      end
    end
  CODE
  [title, text, "Depot.new.first", "::Depot#first"]
end
CASES = [
  near("Control: no module", make: "Box.new"),
  near("Control: one parameter takes it whole", params: "x"),
  near("extend"),
  near("extend on a line of its own", make: "Box.new", between: "box.extend(Parts)"),
  near("extend, method_missing", parts: 'def method_missing(*) = [4.5, 9]'),
  near("extend, alias_method", parts: 'def pair = [4.5, 9]; alias_method [:to, :ary].join("_"), :pair'),
  near("extend, spelled", parts: "def to_ary = [4.5, 9]"),
  near("send extend", make: "Box.new", between: "box.send(:extend, Parts)"),
  near("singleton_class.include", make: "Box.new", between: "box.singleton_class.include(Parts)"),
  near("singleton_class.prepend", make: "Box.new", between: "box.singleton_class.prepend(Parts)"),
  near("class << box", make: "Box.new", between: "class << box; include Parts; end"),
  near("The class includes it", make: "Box.new", between: "Box.include(Parts)"),
  near("Plain yield, extend", walk: "yield self; nil"),
  near("Plain yield, no change of the list, extend", walk: "yield self; nil", change: ""),
  near("No change of the list, extend", change: "@now = nil"),
].freeze
