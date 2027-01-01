# frozen_string_literal: true

# Both nil and the interface have to_i, but the argument or the result
# differs. Only the inherited overload takes nil.
source = <<~RUBY
  class Parent
    def read(x) = :none
  end

  class Child < Parent
    def read(x) = x.nil? ? :none : 1
    def result = read(nil)
  end
RUBY

CASES = ["to_i: (Integer) -> Integer", "to_i: () -> String", "abs: () -> Integer"].map do |member|
  signature = <<~RBS
    interface _Value
      def #{member}
    end
    class Parent
      def read: (nil) -> Symbol
    end
    class Child < Parent
      def read: (_Value) -> Integer
              | ...
    end
  RBS
  [member, { "child.rb" => source, "sig/child.rbs" => signature }, "Child.new.result", "Child#result"]
end
