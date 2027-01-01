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

# The spelling in the parameter is the same. An import selects the
# interface in Shelf, but class Shelf::Child does not nest inside Shelf.
member = "interface _Value\n  def abs: () -> Integer\nend\n"
other = member.sub("abs", "to_i")
declarations = <<~RBS
  class Parent
    def read: (nil) -> Symbol
  end
  class Child < Parent
    def read: (_Value) -> Integer
            | ...
  end
RBS
imported = {
  "child.rb" => source,
  "sig/child.rbs" => "use Shelf::_Value\n#{declarations}",
  "sig/values.rbs" => "#{other}module Shelf\n#{member}end\n"
}
compact = {
  "child.rb" => "module Shelf; end\n" + source.sub("class Child", "class Shelf::Child"),
  "sig/child.rbs" => "#{member}module Shelf\n#{other}end\n" + declarations.sub("class Child", "class Shelf::Child")
}
CASES << ["imported interface", imported, "Child.new.result", "Child#result"]
CASES << ["compact declaration", compact, "Shelf::Child.new.result", "Shelf::Child#result"]
