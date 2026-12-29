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
