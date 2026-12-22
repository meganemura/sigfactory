# A private instance method that Ruby itself calls by name gets its parameter
# from the one call the text shows. `Cart#seen` reads what the method was given.
#
#   bundle exec bin/probe PATH/ruby_called_cases.rb
seed = <<~'RUBY'
  class Cart
    def show = NAME("a")
    def seen = @seen
    private
    def NAME(value) = (@seen = value; RESULT)
  end
RUBY
form = ->(name, m, result, expr) { [name, seed.gsub("NAME", m).sub("RESULT", result), expr, "Cart#seen"] }
CASES = [
  form.call("control: only its own call", "loud", "value", 'c = Cart.new; c.show; c.seen'),
  form.call("coerce, run by Integer#+", "coerce", "[value, 1]", 'c = Cart.new; c.show; 1 + c; c.seen'),
  form.call("exception, run by raise", "exception", "RuntimeError.new", 'c = Cart.new; c.show; (raise c, :sym rescue nil); c.seen'),
  form.call("call, run by a finalizer", "call", "nil", 'c = Cart.new; c.show; o = Object.new; ObjectSpace.define_finalizer(o, c); o = nil; GC.start; c.seen'),
  form.call("method_missing, run by Ruby", "method_missing", "nil", 'c = Cart.new; c.show; c.nope; c.seen'),
  form.call("respond_to_missing?, run by Ruby", "respond_to_missing?", "false", 'c = Cart.new; c.show; c.respond_to?(:zz); c.seen'),
].freeze
