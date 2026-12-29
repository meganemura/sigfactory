# frozen_string_literal: true

# One argument can become two when the value knows how to convert to
# an array. A return in the block also works in the receiver of a def.
def self.converted(title, value, head, body: "yield #{value}", other: "", parameters: "item, code")
  text = <<~CODE
    #{head}
    #{other}class Packing; def visit; #{body}; nil; end; end
    class Shelf
      def pick
        Packing.new.visit { |#{parameters}| return item }
        nil
      end
    end
  CODE
  [title, text, "Shelf.new.pick", "::Shelf#pick"]
end

CASES = []
%w[true false nil].each do |value|
  conversion = "class #{value.capitalize}Class; def to_ary = [42, 43]; end"
  nested = "def (yield #{value}).stamp; end"
  other = "class Note; def visit; yield 42; nil; end; end; "
  CASES << converted("Plain #{value}", value, conversion)
  CASES << converted("Nested receiver with #{value}", value, conversion, body: nested)
  CASES << converted("Same line with #{value}", value, conversion, other: other)
  CASES << converted("No conversion of #{value}", value, "", body: nested)
  CASES << converted("One parameter takes #{value} whole", value, conversion, body: nested, parameters: "item")
end

{ "NilClass" => "nil", "TrueClass" => "true", "FalseClass" => "false",
  "Integer" => "1", "String" => '"parcel"', "Symbol" => ":note" }.each do |owner, value|
  text = <<~CODE
    class #{owner}
      def respond_to_missing?(name, *) = name == ["to", "ary"].join("_").to_sym || super
      def method_missing(name, *) = name == ["to", "ary"].join("_").to_sym ? [1.5, 2] : super
    end
  CODE
  CASES << converted("Implicit conversion of #{owner}", value, text)
end

# No method in these modules spells the conversion. The receiver's
# built-in class need not have an entry in a plain project's signatures.
SPLIT = <<~CODE
  module Split
    def method_missing(*) = [4.5, 9]
  end
CODE
NESTED = "def (yield 3).stamp; end"
INCLUDED = "Integer.include(Split)"
CASES << converted("Included in an integer", "3", SPLIT + INCLUDED, body: NESTED)
CASES << converted("Included above an integer", "3", SPLIT + "Numeric.include(Split)", body: NESTED)
CASES << converted("Prepended to an integer", "3", SPLIT + "Integer.prepend(Split)", body: NESTED)
CASES << converted("Included through an alias", "3", SPLIT + "Item = Integer; Item.include(Split)", body: NESTED)
CASES << converted("Attached by the module", "3", SPLIT + "Split.send(:append_features, Integer)", body: NESTED)
CASES << converted("Included via a second module", "3", SPLIT + "module Unit; include Split; end; Integer.include(Unit)", body: NESTED)
CASES << converted("Same name on a second owner", "3", SPLIT + INCLUDED,
                   other: "class Note; def visit; yield 4.5; nil; end; end; ")
%w[nil true false].each do |value|
  CASES << converted("Module on #{value}", value, SPLIT + "#{value.capitalize}Class.include(Split)", body: "def (yield #{value}).stamp; end")
end
CASES << converted("Included by name", "3", SPLIT + "Integer.send(:include, Split)", body: NESTED)
CASES << converted("Absolute names", "3", SPLIT + "::Integer.include(::Split)", body: NESTED)
CASES << converted("Separate file", "3", "", body: NESTED)
CASES.last[1] = { "a.rb" => SPLIT + INCLUDED + "\n", "b.rb" => CASES.last[1] }
{ "String" => '"box"', "Hash" => "({})", "Range" => "(1..3)", "Integer" => "3" }.each do |klass, value|
  mix = <<~RUBY
    module Split
      def respond_to_missing?(name, *) = name == ["to", "ary"].join("_").to_sym || super
      def method_missing(name, *) = name == ["to", "ary"].join("_").to_sym ? [4.5, 9] : super
    end
    #{klass}.include(Split)
  RUBY
  CASES << converted("Only the implicit conversion on #{klass}", value, mix, body: "def (yield #{value}).stamp; end")
end

# A module need not spell the method's name. Check alternative ways
# of defining it, including names computed away from the definition.
computed = '[:to, :ary].join("_")'
[
  "define_method(#{computed}) { [4.5, 9] }",
  "def parts = [4.5, 9]; alias_method #{computed}, :parts",
  'define_method("to" "_ary") { [4.5, 9] }',
  'define_method([:method, :missing].join("_")) { |*| [4.5, 9] }'
].each_with_index do |definition, index|
  header = "module Parts; #{definition}; end; Integer.include(Parts)"
  CASES << converted("Computed converter #{index}", "3", header, body: NESTED)
  CASES << converted("Plain yield and computed name #{index}", "3", header)
  CASES << converted("Shared line and computed name #{index}", "3", header,
                     other: "class Note; def visit; yield 4.5; nil; end; end; ")
end

parts = "module Parts; define_method(#{computed}) { [4.5, 9] }; end"
["Numeric.include(Parts)", "Integer.prepend(Parts)", "Parts.send(:append_features, Integer)",
 "module Unit; include Parts; end; Integer.include(Unit)"].each do |install|
  CASES << converted("Computed conversion from #{install}", "3", "#{parts}; #{install}", body: NESTED)
end
CASES << converted("Computed name in another file", "3", "", body: NESTED)
CASES.last[1] = { "a.rb" => parts + "; Integer.include(Parts)\n", "b.rb" => CASES.last[1] }

# The class name alone does not make an unrelated owner a class.
%w[Date DateTime].each do |name|
  header = <<~CODE
    Object.send(:remove_const, :#{name}) if defined?(#{name})
    module #{name}
      def method_missing(*) = [4.5, 9]
    end
    Integer.include(#{name})
  CODE
  CASES << converted("A module called #{name}", "3", header, body: NESTED)
end

box = <<~CODE
  class Box
    def initialize
      @items = [1]
      @items << "parcel"
    end
    def visit
      @items.each { |item| @now = item; yield self; @now = nil }
    end
  end
  #{parts}
  Box.include(Parts)
  class Depot
    def first
      Box.new.visit { |x, y| return x }
      nil
    end
  end
CODE
CASES << ["Computed conversion of the iterator itself", box, "Depot.new.first", "::Depot#first"]
