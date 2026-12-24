# frozen_string_literal: true

# Defs with no block and no computed name, whose local another method writes through a Binding of
# their frame. `give` calls a computed name with nothing handed on, and `stamp` one with a name and a
# value, as the rule asks. In the form of bin/probe.
shape = lambda do |body, more = ""|
  <<~RUBY
    class Pad
      WORD = "bindings".chomp("s")
      def give(how) = public_send(how)
      def stamp(frame, how = %w[local variable set].join("_")) = frame.public_send(how, :x, "s")
      def note(frame) = frame
      def maker = Kernel.method(WORD)
      def open_maker = Kernel.instance_method(WORD)
    #{more.gsub(/^/, "  ")}
      def get
        x = 1
        #{body}
        x
      end
    end
  RUBY
end
get = "Pad.new.get"
CASES = [
  ["right", shape.("note(self)"), get, "Pad#get"],
  ["right, a method object that gives nothing", shape.("maker"), get, "Pad#get"],
  ["a method object", shape.("stamp(maker.call)"), get, "Pad#get"],
  ["a method object by its short call", shape.("stamp(maker.())"), get, "Pad#get"],
  ["a method object by brackets", shape.("stamp(maker[])"), get, "Pad#get"],
  ["an unbound method", shape.("stamp(open_maker.bind_call(self))"), get, "Pad#get"],
  ["a method object as a Proc", shape.("stamp(maker.to_proc.call)"), get, "Pad#get"],
  ["a method object handed as a block", shape.("stamp(instance_exec(&maker))"), get, "Pad#get"],
  ["a method object that is composed", shape.("stamp((maker >> method(:note)).call)"), get, "Pad#get"],
  ["a method object, called in a parameter's place", shape.("note(1)", "def odd(frame = maker.call) = stamp(frame)"), get, "Pad#get"],
  ["a name handed as a block", shape.("stamp([Kernel].map(&word).first)", "def word = WORD.to_sym"), get, "Pad#get"],
  ["a name handed as a block, in the call", shape.("stamp([Kernel].map(&WORD.to_sym).first)"), get, "Pad#get"],
  ["a name's own Proc", shape.("stamp(WORD.to_sym.to_proc.call(Kernel))"), get, "Pad#get"],
  ["a sum by a name", shape.("stamp([Kernel].sum(nil.to_a, &WORD.to_sym))"), get, "Pad#get"],
  ["reduce by a name", shape.("stamp([Kernel].inject(Kernel, WORD.to_sym))"), get, "Pad#get"],
  ["reduce by a name, with one", shape.("stamp([Kernel, nil].inject(WORD.to_sym))"), get, "Pad#get"],
  ["a method made of a method in a local", shape.("stamp(late)", "maker = Kernel.instance_method(WORD)\ndefine_method(:late, maker)"), get, "Pad#get"],
  ["a method made of a method in a constant", shape.("stamp(late)", "MAKER = Kernel.instance_method(WORD)\ndefine_method(:late, MAKER)"), get, "Pad#get"],
  ["a second name by a send", shape.("stamp(late)", "send(:alias_method, :late, WORD)"), get, "Pad#get"],
  ["a second name by a method object", shape.("stamp(late)", "method(:alias_method).call(:late, WORD)"), get, "Pad#get"],
  ["a second name by a bound method", shape.("stamp(late)", "Module.instance_method(:alias_method).bind_call(self, :late, WORD)"), get, "Pad#get"],
  ["a method made by a send", shape.("stamp(late)", "send(:define_method, :late, Kernel.instance_method(WORD))"), get, "Pad#get"],
  ["a method made by a singleton's", shape.("stamp(late)", "def late_in = singleton_class.define_method(:late, Kernel.instance_method(WORD))\ndef initialize = late_in"), get, "Pad#get"],
  ["a second name of a list", shape.("stamp(late)", "[[:late, WORD]].each { |pair| alias_method(*pair) }"), get, "Pad#get"],
  ["a second name in a refinement", shape.("stamp(late)", "alias_method(:late, *[WORD])"), get, "Pad#get"],
  ["a method that a module lends", shape.("stamp(Kernel.late)", "Kernel.singleton_class.alias_method(:late, WORD)"), get, "Pad#get"],
  ["a method published by a name", shape.("stamp(self.class.new.late)", "alias_method :late, WORD"), get, "Pad#get"]
].freeze
