# frozen_string_literal: true

# A test puts another body in place of a method for a while. The value it
# gives reaches every method that calls it. The library that does so is
# loaded by the expression, as no text of the app holds it.
MOCK = "Object.class_eval { def stub(name, value) = (old = method(name); define_singleton_method(name) { value }; begin; yield; ensure; define_singleton_method(name, old); end) }"
EXPECTS = "Object.class_eval { def expects(name) = define_singleton_method(name) { nil } }"
CASES = [
  ["an object's own method", "x = Crate.new\n    x.stub(:own, 3) { x.held }", "Crate#held", MOCK],
  ["a class's own method", "Crate.stub(:kind, 3) { Crate.held }", "Crate.held", MOCK],
  ["a class's method that must be called", "Crate.expects(:kind)\n    Crate.held", "Crate.held", EXPECTS],
  ["a name that the text computes", "Crate.stub([\"ki\", \"nd\"].join, 3) { Crate.held }", "Crate.held", MOCK],
  ["a stub that only raises", "Crate.stub(:kind, -> { raise \"no\" }) { 1 }\n    Crate.held", "Crate.held", MOCK],
  ["a stub of another class", "Other.stub(:kind, 3) { 1 }\n    Crate.held", "Crate.held", MOCK],
  ["no stub", "Crate.held", "Crate.held", MOCK]
].map do |name, body, target, library|
  [name, <<~RUBY, "(#{library}; Trial.run)", target]
    class Crate
      def own = "a"
      def held = own
      def self.kind = "b"
      def self.held = kind
    end
    class Other
      def self.kind = "c"
    end
    class Trial
      def self.run
        #{body}
      end
    end
  RUBY
end
