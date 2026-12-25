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
  "yh" => ["the example's instance_exec", own, helper.("class RSpec::Core::ExampleGroup\n  def instance_exec(*all, &run)\n    singleton_class.define_method(:zWORD) { 1 }\n    super\n  end\nend\n")],
  "yi" => ["a name from another file", let, helper.("require_relative \"WORD_name\"\nRSpec::Core::ExampleGroup.define_singleton_method(ZNAME) { |name, &_| define_method(name) { 1 } }\n").merge("spec/support/WORD_name.rb" => "ZNAME = :let\n")],
  "yj" => ["a name handed from another file", let, helper.("require_relative \"WORD_name\"\nZover.on(RSpec::Core::ExampleGroup, :let)\n").merge("spec/support/WORD_name.rb" => "module Zover\n  def self.on(owner, called) = owner.define_singleton_method(called) { |name, &_| define_method(name) { 1 } }\nend\n")],
  "yk" => ["the groups' class under a second name", let, helper.("Zg = RSpec::Core::ExampleGroup\nclass Zg\n  def self.let(name, &) = define_method(name) { 1 }\nend\n")],
  "yl" => ["class << a second name", let, helper.("Zg = RSpec::Core::ExampleGroup\nclass << Zg\n  def let(name, &) = define_method(name) { 1 }\nend\n")],
  "ym" => ["a refinement", let.sub("RSpec.describe", "using ZrefWORD\nRSpec.describe"), helper.("module ZrefWORD\n  refine RSpec::Core::ExampleGroup.singleton_class do\n    def let(name, &) = define_method(name) { 1 }\n  end\nend\n")],
  "yn" => ["a method of another class, carried over", let, helper.("class Zpack\n  def self.let(name, &) = 1\nend\nRSpec::Core::ExampleGroup.singleton_class.send(:define_method, :let) { |name, &_| define_method(name) { Zpack.let(name) } }\n")],
  "yo" => ["a module of the configuration below a class", let, helper.("class Zpack\n  module Zin\n    def let(name, &) = super(name) { 1 }\n  end\nend\nRSpec.configure { |config| config.extend Zpack::Zin }\n")],
  "yp" => ["the module by const_get", let, helper.("RSpec::Core.const_get(:Memoized.name + \"Helpers\").const_get(:ClassMethods).prepend(Module.new { def let(name, &) = super(name) { 1 } })\n")],
  "yq" => ["the group's class by a method", let, helper.("def zgroup = RSpec::Core::ExampleGroup\nzgroup.singleton_class.class_eval do\n  def let(name, &) = define_method(name) { 1 }\nend\n")],
  "yr" => ["an alias of another's name", let, helper.("class RSpec::Core::ExampleGroup\n  class << self\n    def zother(name, &) = define_method(name) { 1 }\n    alias_method :let, :zother\n  end\nend\n")],
  "ys" => ["the hook that adds a method", let, helper.("class RSpec::Core::ExampleGroup\n  def self.method_added(name)\n    super\n    return if @zbusy || !name.start_with?(\"zy\")\n    @zbusy = true\n    define_method(name) { 1 }\n    @zbusy = false\n  end\nend\n")],
  "yt" => ["let_it_be of the project (right)", let.sub("let(:", "let_it(:"), helper.("module ZlWORD\n  def let_it(name, &) = define_method(name, &)\nend\nRSpec.configure { |config| config.extend ZlWORD }\n")]
}]
