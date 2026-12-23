# frozen_string_literal: true

# An operator is said to raise on nil, by a line on NilClass. A signature of
# the app or of a gem that asks for one of Ruby's own operator interfaces then
# takes nil for such an object, and its overload for nil is never reached.
# So no interface that such a signature names is let through, and `+`, `>`, and
# `<` give no type anywhere in this app: operator_shop_cases.rb has the controls.
SHOP = { "write" => {
  "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
  "sig/crate.rbs" => <<~RBS,
    interface _Summed
      include RBS::Ops::_Add[untyped, untyped]
    end
    class Crate
      type placed = RBS::Ops::_LessThan[untyped, untyped]
      def self.plus: (RBS::Ops::_Add[untyped, untyped] x) -> ::Integer
                   | (nil) -> nil
      def self.above: (Comparable::_CompareToZero x) -> ::Integer
                    | (nil) -> nil
      def self.summed: (_Summed x) -> ::Integer
                     | (nil) -> nil
      def self.placed: (placed x) -> ::Integer
                     | (nil) -> nil
      def self.bounded: [T < RBS::Ops::_Add[untyped, untyped]] (T x) -> ::Integer
                      | (nil) -> nil
    end
  RBS
  "app/models/crate.rb" => "class Crate\n#{%w[plus above summed placed bounded].map { "  def self.#{_1}(x) = x && 1\n" }.join}end\n",
  "app/models/q.rb" => "class Q\n  def int(on) = on == 1 ? 3 : nil\n  def sum = int(1) + 1\n  def more = int(1) > 1\n  def less = int(1) < 1\n#{%w[plus above summed placed bounded].map { "  def #{_1} = Crate.#{_1}(int(2))\n" }.join}end\n"
} }.freeze
CASES = [["a sum beside them", nil, "4", "Q#sum"], ["more beside them", nil, "true", "Q#more"], ["less beside them", nil, "false", "Q#less"],
         *%w[plus above summed placed bounded].map { ["a signature's #{_1}", nil, "nil", "Q##{_1}"] }].freeze
