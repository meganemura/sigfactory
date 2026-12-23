# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A generic call whose type parameter only its block binds, at the end of a def, is solved from the
# skeleton's `-> untyped` unless the rounds read it without that expected type, as they do by default;
# the cases also run with SIGFACTORY_GENERIC_TAIL=0.
SRC = {
  "sig/box.rbs" => "class Box\n  def self.within: [A] () { () -> A } -> A?\nend\n",
  "lib/probe.rb" => <<~R
    class Box
      def self.within = yield
    end
    class Q
      def within
        Box.within { 1 }
      end
      def bump
        1.then { |x| x + 1 }
      end
      def broken
        [1].each { break "s" }
      end
      def skipped(c = true)
        1.then do |x|
          next "s" if c
          x
        end
      end
      def chosen(x)
        1.then { Array(x) }
      end
      def fetched
        { a: 1 }.fetch(:b) { "s" }
      end
      def memo
        [1].each_with_object([]) { |x, a| a << x.to_s }
      end
      def inner(c = true)
        [1].map { |x| [x].map { |y| next "s" if c; y } }
      end
      def v = "s"
      def called
        Box.within { v }
      end
      def rescued
        1.then { Integer("x") }
      rescue ArgumentError
        "s"
      end
    end
  R
}.freeze
CASES = [
  ["GT1 a generic class method at the end of a def", SRC, "Q.new.within", "Q#within"],
  ["GT2 then at the end of a def", SRC, "Q.new.bump", "Q#bump"],
  ["GT3 break gives the call another value", SRC, "Q.new.broken", "Q#broken"],
  ["GT4 next gives the block another value", SRC, "Q.new.skipped", "Q#skipped"],
  ["GT5 an overload chosen by an untyped argument in the block", SRC, "Q.new.chosen(nil)", "Q#chosen"],
  ["GT6 fetch with a default block", SRC, "Q.new.fetched", "Q#fetched"],
  ["GT7 each_with_object returns its memo", SRC, "Q.new.memo", "Q#memo"],
  ["GT8 next in an inner block", SRC, "Q.new.inner", "Q#inner"],
  ["GT9 a rescue gives the def another value", SRC, "Q.new.rescued", "Q#rescued"],
  ["GT10 the block calls a method named like the written local", SRC, "Q.new.called", "Q#called"]
].freeze
