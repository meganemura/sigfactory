# More private instance methods that Ruby itself calls by name, beside
# ruby_called_cases.rb: `dig` from Array#dig and Hash#dig, the two methods of
# a time zone object, and `puts` on an object set as $stdout.
# ruby_calls_more.rb asks Ruby alone the same.
#
#   bundle exec bin/probe PATH/ruby_called_more_cases.rb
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
  form.call("dig, run by Array#dig", "dig", "nil", 'c = Cart.new; c.show; [c].dig(0, :a); c.seen'),
  form.call("dig, run by Hash#dig", "dig", "nil", 'c = Cart.new; c.show; { a: c }.dig(:a, 1); c.seen'),
  form.call("utc_to_local, run by Time#localtime", "utc_to_local", "value", 'c = Cart.new; c.show; Time.now.localtime(c); c.seen'),
  form.call("local_to_utc, run by Time.new", "local_to_utc", "value", 'c = Cart.new; c.show; Time.new(2000, 1, 1, 0, 0, 0, in: c); c.seen'),
  form.call("puts, run by Kernel#puts", "puts", "nil", 'c = Cart.new; c.show; old = $stdout; $stdout = c; Kernel.puts(1); $stdout = old; c.seen'),
].freeze
