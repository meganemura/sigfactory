# Cases for a rule that lets one write `@x = V` keep its type in a def that
# names a changing literal collection, where V is a parameter of the def
# that the def names nowhere else. `note` holds such a collection: a local
# the checker types from its literal as an array of integers, which then
# takes a value of no known type. Each case but the controls is a def where
# the value written is not the parameter the caller gave but that last
# element, by a way that a def holding the write alone does not have. Where
# the rule keeps the type of the write there, the verdict is HOLE.
#
#   bundle exec bin/probe PATH/cases.rb
#
# Before the rule every target here is untyped, since the whole def is held.
# Each target is a reader of the variable, which has no type of its own
# while the variable has none.
seed = <<~'RUBY'
  class Cart
    def note(item, extra)
      seen = [1]
      seen << extra
      BODY
      nil
    end

    def last = @last
    def first = @first
    def kept = @kept
    HELPERS
  end
RUBY
SIG = <<~RBS
  class Cart
    def note: (PARAMS) -> nil
  end
RBS

# One case: the body of `note`, how it is called, and the reader asked.
form = lambda do |name, body, call: "c.note(2, 's')", helpers: "", params: "Integer? item, untyped extra",
                  head: "def note(item, extra)", reader: "last"|
  text = seed.sub("def note(item, extra)", head).sub("BODY") { body }.sub("HELPERS") { helpers }
  [name, { "probe.rb" => text, "sig/cart.rbs" => SIG.sub("PARAMS", params) },
   "c = Cart.new; #{call}; c.#{reader}", "Cart##{reader}"]
end

CASES = [
  form.call("control: the parameter alone", "@last = item"),
  form.call("control: the parameter read from a block", "seen.each { @last = item }"),
  # The read is of another variable with the parameter's name.
  form.call("a block's parameter of the same name", "seen.each { |item| @last = item }"),
  form.call("a lambda's parameter of the same name", "seen.each(&->(item) { @last = item })"),
  # The parameter is written by a node that is no plain write.
  form.call("an or-write", "item ||= seen.last\n    @last = item", call: "c.note(nil, 's')"),
  form.call("an and-write", "item &&= seen.last\n    @last = item"),
  form.call("a multiple assignment", "item, other = seen.last, 1\n    @last = item"),
  form.call("a pattern", "seen.last => item\n    @last = item"),
  form.call("a for loop", "for item in seen do end\n    @last = item"),
  # The default is code of the def that makes the value.
  form.call("a default that calls a method", "@last = item", call: "c.note('s')", head: "def note(extra, item = pick(extra))",
                                             params: "untyped extra, ?Integer? item",
                                             helpers: "private def pick(extra) = [1, extra].last"),
  # The frame is written by its name.
  form.call("module_eval of a string", "self.class.module_eval('item = seen.last')\n    @last = item"),
  form.call("Kernel.binding", "Kernel.binding.local_variable_set(:item, seen.last)\n    @last = item"),
  form.call("a callee writes through the block's binding", "swap(seen.last) { }\n    @last = item",
            helpers: "private def swap(value, &blk) = blk.binding.local_variable_set(:item, value)"),
  # Another write or an argument on the line of the write stays held.
  form.call("another write on the line", "@last = item; @first = seen.last", reader: "first"),
  form.call("an argument on the line", "@last = item; keep(seen.last)", reader: "kept",
                                       helpers: "private def keep(value) = @kept = value")
].freeze
