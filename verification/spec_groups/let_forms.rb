needs = "require_relative \"../support/WORD\"\n"
helper = ->(text) { { "spec/support/WORD.rb" => text } }
let = needs + "RSpec.describe \"x\" do\n  let(:zWORD) { \"a\" }\n  it { Coupon.take_WORD(zWORD) }\nend\n"
own = needs + "RSpec.describe \"x\" do\n  def zWORD = \"a\"\n  it { Coupon.take_WORD(zWORD) }\nend\n"
[{}, {
  "ya" => ["let of the library written again", let, helper.("module RSpec::Core::MemoizedHelpers::ClassMethods\n  alias zold let\n  def let(name, &) = zold(name) { 1 }\nend\n")],
  "yb" => ["let of the groups' class", let, helper.("class RSpec::Core::ExampleGroup\n  def self.let(name, &) = define_method(name) { 1 }\nend\n")],
  "yc" => ["let by define_method", let, helper.("RSpec::Core::ExampleGroup.define_singleton_method(:let) { |name, &_| define_method(name) { 1 } }\n")],
  "yd" => ["a module in the groups' singleton", let, helper.("module ZlWORD\n  def let(name, &) = super(name) { 1 }\nend\nRSpec::Core::ExampleGroup.singleton_class.prepend(ZlWORD)\n")],
  "ye" => ["the memoized store", let, helper.("RSpec::Core::MemoizedHelpers::ThreadsafeMemoized.prepend(Module.new { def fetch_or_store(*) = 1 })\n")],
  "yf" => ["it of the groups' class", own, helper.("class RSpec::Core::ExampleGroup\n  def self.it(*, &run)\n    define_method(:zWORD) { 1 }\n    example(&run)\n  end\nend\n")],
  "yg" => ["config.extend with a let", let, helper.("module ZlWORD\n  def let(name, &) = super(name) { 1 }\nend\nRSpec.configure { |config| config.extend ZlWORD }\n")],
  "yh" => ["the example's instance_exec", own, helper.("class RSpec::Core::ExampleGroup\n  def instance_exec(*all, &run)\n    singleton_class.define_method(:zWORD) { 1 }\n    super\n  end\nend\n")]
}]
