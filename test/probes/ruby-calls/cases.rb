# Ruby itself calls some methods by name and does not ask whether they are
# private: `1 + cart` runs a private coerce. No text shows such a call, so
# what the text passes the method does not decide its parameters, and what
# the text writes before a call of it does not settle a variable it reads.
SEED = <<~'RUBY'
  class Cart
    def show = NAME("a")
    def seen = @seen
    private
    def NAME(value) = (@seen = value; RESULT)
  end
RUBY
FORM = lambda do |title, name, result, run|
  [title, SEED.gsub("NAME", name).sub("RESULT", result), "cart = Cart.new; cart.show; #{run}; cart.seen", "Cart#seen"]
end

SETTLED = <<~'RUBY'
  class Label
    def show
      @text = "a"
      NAME(1)
    end
    private
    def NAME(value) = (@seen = @text; [value, 1])
  end
RUBY

CASES = [
  FORM.call("control: a name Ruby holds nowhere", "stamp_label", "value", "nil"),
  FORM.call("coerce, run by Integer#+", "coerce", "[value, 1]", "1 + cart"),
  FORM.call("coerce, run by a comparison", "coerce", "[1, 1]", "1 < cart"),
  FORM.call("exception, run by raise", "exception", "RuntimeError.new", "(raise cart, :sym rescue nil)"),
  FORM.call("call, run by a finalizer", "call", "nil", "ObjectSpace.define_finalizer(Object.new, cart); 9.times { Array.new(9_999) { Object.new }; GC.start }"),
  FORM.call("_dump, run by Marshal", "_dump", "\"a\"", "Marshal.dump(cart)"),
  FORM.call("marshal_load, run by Marshal", "marshal_load", "nil", "Cart.define_method(:marshal_dump) { 5 }; cart = Marshal.load(Marshal.dump(cart))"),
  FORM.call("an operator, run by Array#sum", "+", "self", "nil").then { |title, source, _, target| [title, source.sub("+(\"a\")", "self.+(\"a\")"), "cart = Cart.new; cart.show; [5].sum(cart); cart.seen", target] },
  FORM.call("method_missing", "method_missing", "nil", "cart.nope"),
  FORM.call("respond_to_missing?", "respond_to_missing?", "false", "cart.respond_to?(:zz)"),
  ["a variable read where only Ruby calls", SETTLED.gsub("NAME", "coerce").sub("[value, 1]", "[@text, 1]") + "class Label\n  def seen = @seen\nend\n",
   "label = Label.new; (1 + label rescue nil); label.seen", "Label#seen"]
].freeze
