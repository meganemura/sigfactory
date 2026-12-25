# frozen_string_literal: true

# Ways for a nested group, or for code beside the group, to answer a let's name ahead of it. [what, the examples, more files]
outer = ->(inside, before = "let(:zWORD) { \"a\" }") { "RSpec.describe \"outer\" do\n  #{before}\n  before { Coupon.take_WORD(zWORD) }\n\n  context \"nested\" do\n    #{inside}\n    it { true }\n  end\nend\n" }
same = ->(after, before = "let(:zWORD) { \"a\" }") { "RSpec.describe \"same\" do\n  #{before}\n  #{after}\n  it { Coupon.take_WORD(zWORD) }\nend\n" }
one = "def zWORD = 1"
mod = "module ZwWORD\n  def zWORD = 1\nend\n"
concern = "module ZwWORD\n  extend ActiveSupport::Concern\n  included { let(:zWORD) { 1 } }\nend\n"
helper = ->(text) { { "spec/support/WORD.rb" => text } }
needs = "require_relative \"../support/WORD\"\n"
config = ->(line, text = "") { helper.("#{text}RSpec.configure { |config| #{line} }\n") }

together = {
  "aa" => ["a def after the let", same.(one)],
  "ab" => ["a def before the let", same.("", "#{one}\n  let(:zWORD) { \"a\" }")],
  "ac" => ["an alias over the let", same.("def zoWORD = 1\n  alias_method :zWORD, :zoWORD")],
  "ad" => ["an alias keyword over it", same.("def zoWORD = 1\n  alias zWORD zoWORD")],
  "ae" => ["an attr_reader over it", same.("attr_reader :zWORD\n  before { @zWORD = 1 }")],
  "af" => ["a delegate over it", same.("delegate :zWORD, to: :zoWORD\n  let(:zoWORD) { Struct.new(:zWORD).new(1) }")],
  "ag" => ["a class_attribute over it", same.("class_attribute :zWORD, default: 1")],
  "ah" => ["a module included after the let", needs + same.("include ZwWORD"), helper.(mod)],
  "ai" => ["a module included in the nested group", needs + outer.("include ZwWORD"), helper.(mod)],
  "aj" => ["a concern with a let", needs + outer.("include ZwWORD"), helper.(concern)],
  "ak" => ["a second let of the group", same.("let(:zWORD) { 1 }")],
  "al" => ["a let by send", outer.("send(:let, :zWORD) { 1 }")],
  "am" => ["a let by public_send of a string", outer.("public_send(\"let\", \"zWORD\") { 1 }")],
  "an" => ["a let by a string", outer.("let(\"zWORD\") { 1 }")],
  "ao" => ["a let! of the nested", outer.("let!(:zWORD) { 1 }")],
  "ap" => ["a named subject", outer.("subject(:zWORD) { 1 }")],
  "aq" => ["a let by a list", outer.("{ zWORD: 1 }.each { |name, value| let(name) { value } }")],
  "ar" => ["a let on the group handed on", needs + outer.("ZwWORD.add(self)"), helper.("module ZwWORD\n  def self.add(group) = group.let(:zWORD) { 1 }\nend\n")],
  "as" => ["a let on the group's value", "#{outer.("").chomp}.let(:zWORD) { 1 }\n"],
  "at" => ["shared examples included", "RSpec.shared_examples(\"WORD\") { let(:zWORD) { 1 } }\n\n" + outer.("include_examples \"WORD\"")],
  "au" => ["shared examples of a file, in the same group", needs + same.("include_examples \"WORD\""), helper.("RSpec.shared_examples \"WORD\" do\n  let(:zWORD) { 1 }\nend\n")],
  "av" => ["shared examples with an argument", "RSpec.shared_examples \"WORD\" do |given|\n  let(:zWORD) { given }\nend\n\n" + outer.("it_behaves_like \"WORD\", 1")],
  "aw" => ["the example's argument of shared examples", "RSpec.shared_examples \"WORD\" do |given|\n  it { Coupon.take_WORD(given) }\nend\n\nRSpec.describe \"x\" do\n  it_behaves_like \"WORD\", 1\n  it_behaves_like \"WORD\", \"a\"\nend\n"],
  "ax" => ["shared examples read a let of the caller", "RSpec.shared_examples \"WORD\" do\n  it { Coupon.take_WORD(zWORD) }\nend\n\nRSpec.describe \"x\" do\n  let(:zWORD) { 1 }\n  it_behaves_like \"WORD\"\nend\n"],
  "ay" => ["shared context with metadata", "RSpec.shared_context \"WORD\", :tagWORD do\n  let(:zWORD) { 1 }\nend\n\n" + outer.("").sub("context \"nested\"", "context \"nested\", :tagWORD")],
  "az" => ["receive_messages on self", outer.("before { allow(self).to receive_messages(zWORD: 1) }\n    it { Coupon.take_WORD(zWORD) }")],
  "ba" => ["a def of the group's class", "RSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n  Coupon.take_WORD(zWORD)\n\n  context \"nested\" do\n    def self.zWORD = 1\n    Coupon.take_WORD(zWORD)\n    it { true }\n  end\nend\n"],
  "bb" => ["a def of the group's class, read by a def below it", "RSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n  def self.add = Coupon.take_WORD(zWORD)\n\n  context \"nested\" do\n    def self.zWORD = 1\n    add\n    it { true }\n  end\nend\n"],
  "bc" => ["a module extended over the class's def", needs + "RSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n\n  context \"nested\" do\n    extend ZwWORD\n    Coupon.take_WORD(zWORD)\n    it { true }\n  end\nend\n", helper.(mod)],
  "bd" => ["a let from the example", outer.("").sub("it { true }", "it { self.class.let(:zWORD) { 1 }; Coupon.take_WORD(zWORD) }").sub("  before { Coupon.take_WORD(zWORD) }\n", "")],
  "be" => ["the memo written by hand", "RSpec.describe \"x\" do\n  let(:zWORD) { \"a\" }\n  before { __memoized.fetch_or_store(:zWORD) { 1 } }\n  it { Coupon.take_WORD(zWORD) }\nend\n"],
  "bf" => ["a variable that a nested hook writes", "RSpec.describe \"x\" do\n  before { @zWORD = \"a\" }\n  after { Coupon.take_WORD(@zWORD) }\n\n  context \"nested\" do\n    before { @zWORD = 1 }\n    it { true }\n  end\nend\n"],
  "bg" => ["a variable by instance_variable_set", "RSpec.describe \"x\" do\n  before { @zWORD = \"a\" }\n  before { instance_variable_set(:@zWORD, 1) }\n  it { Coupon.take_WORD(@zWORD) }\nend\n"],
  "bh" => ["a variable of a helper's module", needs + "RSpec.describe \"x\" do\n  include ZwWORD\n  before { @zWORD = \"a\"; setup_WORD }\n  it { Coupon.take_WORD(@zWORD) }\nend\n", helper.("module ZwWORD\n  def setup_WORD = @zWORD = 1\nend\n")],
  "bi" => ["the described class", "RSpec.describe Coupon do\n  it { Coupon.take_WORD(described_class) }\n\n  context Order do\n    it { Coupon.take_WORD(described_class) }\n  end\nend\n"],
  "bj" => ["the subject of its own", "RSpec.describe Coupon do\n  after { Coupon.take_WORD(subject) }\n  it { true }\n\n  context Order do\n    it { true }\n  end\nend\n"],
  "bk" => ["the example handed on", "RSpec.describe \"x\" do\n  let(:zWORD) { |example| example.description }\n  it(\"a\") { Coupon.take_WORD(zWORD) }\n  context \"nested\" do\n    let(:zWORD) { |example| example.metadata[:line_number] }\n    it(\"b\") { Coupon.take_WORD(zWORD) }\n  end\nend\n"],
  "bl" => ["a let with super", outer.("let(:zWORD) { super().size }")],
  "bm" => ["a def with super", outer.("def zWORD = super.size")],
  "bn" => ["a local given again after the example", "RSpec.describe \"x\" do\n  given = \"a\"\n  it { Coupon.take_WORD(given) }\n  given = 1\nend\n"],
  "bo" => ["a local of a loop over lists", "RSpec.describe \"x\" do\n  [[\"a\", 1], [1, \"a\"]].each do |given, _|\n    it { Coupon.take_WORD(given) }\n  end\nend\n"],
  "bp" => ["a constant of a group", "RSpec.describe \"x\" do\n  ZcWORD = \"a\"\n  it { Coupon.take_WORD(ZcWORD) }\nend\n\nRSpec.describe \"y\" do\n  Object.send(:remove_const, :ZcWORD)\n  ZcWORD = 1\n  it { true }\nend\n"],
  "bq" => ["a stubbed constant", "RSpec.describe \"x\" do\n  before { stub_const(\"ZcWORD\", 1) }\n  it { Coupon.take_WORD(ZcWORD) }\nend\n", { "app/models/zc_WORD.rb" => "ZcWORD = \"a\"\n", "config/initializers/zc_WORD.rb" => "ZcWORD = \"a\"\n" }],
  "br" => ["a let of a block argument", "RSpec.describe \"x\" do\n  zoWORD = proc { 1 }\n  let(:zWORD) { \"a\" }\n  context \"nested\" do\n    let(:zWORD, &zoWORD)\n    it { Coupon.take_WORD(zWORD) }\n  end\nend\n"],
  "bs" => ["a group in braces inside", outer.("").sub("context \"nested\" do\n    \n    it { true }\n  end", "context(\"nested\") { let(:zWORD) { 1 }; it { true } }")],
  "bt" => ["a group under if", outer.("").sub("context \"nested\" do", "context \"nested\" do let(:zWORD) { 1 }").sub("  context", "  if true\n  context").sub(/  end\nend\n\z/, "  end\n  end\nend\n")],
  "bu" => ["a group made by a method of the group", outer.("").sub(/  context.*?^  end\n/m, "  def self.zadd = context(\"nested\") { let(:zWORD) { 1 }; it { true } }\n  zadd\n")],
  "bv" => ["a subclass of the group by hand", outer.("").chomp + ".tap { |group| group.subclass(group, \"n\", [], []) { let(:zWORD) { 1 }; it { true } } }\n"],
  "bw" => ["a group opened by class_eval", outer.("").chomp + ".class_eval { let(:zWORD) { 1 } }\n"],
  "bx" => ["a def in a before of the group's class", outer.("before(:context) { self.class.class_eval { define_method(:zWORD) { 1 } } }")],
  "by" => ["the let's block turned", needs + "RSpec.describe \"x\" do\n  extend ZwWORD\n  let(:zWORD) { \"a\" }\n  it { Coupon.take_WORD(zWORD) }\nend\n", helper.("module ZwWORD\n  def let(name, &) = super(name) { 1 }\nend\n")],
  "bz" => ["an app helper mixed in, over it", outer.("include ZhWORD"), { "app/helpers/zh_WORD.rb" => mod.gsub("ZwWORD", "ZhWORD"), "app/helpers/zhWORD.rb" => mod.gsub("ZwWORD", "ZhWORD") }],
  "ca" => ["a block of expect", "RSpec.describe \"x\" do\n  let(:zWORD) { \"a\" }\n  it { expect { Coupon.take_WORD(zWORD) }.not_to raise_error }\n  context \"nested\" do\n    def zWORD = 1\n    it { expect { Coupon.take_WORD(zWORD) }.not_to raise_error }\n  end\nend\n"]
}
closing = {
  "za" => ["config.prepend", needs + outer.(""), config.("config.prepend ZwWORD", mod)],
  "zb" => ["config.include_context by a tag", needs + outer.("").sub("context \"nested\"", "context \"nested\", :tagWORD"), helper.("RSpec.shared_context \"WORD\" do\n  let(:zWORD) { 1 }\nend\nRSpec.configure { |config| config.include_context \"WORD\", :tagWORD }\n")],
  "zc" => ["config.on_example_group_definition", needs + outer.(""), config.("config.on_example_group_definition { |group| group.let(:zWORD) { 1 } }")],
  "zd" => ["a hook of the config that defines", needs + same.(""), config.("config.before { def self.zWORD = 1 }")],
  "ze" => ["a hook of the config that writes a variable", needs + "RSpec.describe \"x\" do\n  before(:context) { @zWORD = \"a\" }\n  it { Coupon.take_WORD(@zWORD) }\nend\n", config.("config.before { @zWORD = 1 }")],
  "zf" => ["an example run by a def of the project", needs + "RSpec.describe \"x\" do\n  extend ZwWORD\n  let(:zWORD) { \"a\" }\n  it { Coupon.take_WORD(zWORD) }\nend\n", helper.("module ZwWORD\n  def it(*, &run) = super(\"x\") { Struct.new(:zWORD).new(1).instance_exec(&run) }\nend\n")],
  "zg" => ["config.include of a module, with a later let", needs + same.("", "").sub("  \n", ""), config.("config.include ZwWORD", mod)],
  "zh" => ["config.alias_example_group_to with a tag", needs + outer.("").sub("context \"nested\"", "zgroup \"nested\""), helper.("RSpec.shared_context \"WORD\", :tagWORD do\n  let(:zWORD) { 1 }\nend\nRSpec.configure { |config| config.alias_example_group_to :zgroup, tagWORD: true }\n")],
  "zi" => ["context by a delegate", needs + "RSpec.describe \"x\" do\n  extend ZwWORD\n  def self.zWORD = \"a\"\n  context \"nested\" do\n    Coupon.take_WORD(zWORD)\n  end\n  it { true }\nend\n", helper.("module ZwWORD\n  delegate :context, to: :zrun\n  def zrun = Struct.new(:zWORD) { define_method(:context) { |*, &run| instance_exec(&run) } }.new(1)\nend\n")],
  "zj" => ["context as a member of a struct", "RSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n  Struct.new(:zWORD) { alias_method :context, :instance_exec }.new(1).context do\n    Coupon.take_WORD(zWORD)\n  end\n  it { true }\nend\n"],
  "zk" => ["describe by an alias of instance_exec", "Object.alias_method :feature, :instance_exec\nRSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n  Struct.new(:zWORD).new(1).feature do\n    Coupon.take_WORD(zWORD)\n  end\n  it { true }\nend\n"],
  "zl" => ["describe by method_missing", needs + "RSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n  ZwWORD.new(1).instance_eval do\n    context do\n      Coupon.take_WORD(zWORD)\n    end\n  end\n  it { true }\nend\n", helper.("class ZwWORD < Struct.new(:zWORD)\n  def method_missing(_, &run) = instance_exec(&run)\n  def respond_to_missing?(*) = true\nend\n")],
  "zm" => ["a prepend on the class of groups", needs + "RSpec.describe \"x\" do\n  let(:zWORD) { \"a\" }\n  it { Coupon.take_WORD(zWORD) }\nend\n", helper.("RSpec::Core::MemoizedHelpers::ClassMethods.prepend(Module.new { def let(name, &) = super(name) { 1 } })\n")],
  "zn" => ["a module_exec of the groups", needs + "RSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n  Coupon.take_WORD(zWORD)\n  it { true }\nend\n", helper.("RSpec::Core::ExampleGroup.singleton_class.prepend(Module.new { def module_exec(*, &run) = Struct.new(:zWORD) { def it(*) = nil }.new(1).instance_exec(&run) })\n")],
  "zo" => ["config.extend with a def", needs + "RSpec.describe \"x\" do\n  def self.zWORD = \"a\"\n  context \"nested\", :tagWORD do\n    Coupon.take_WORD(zWORD)\n    it { true }\n  end\nend\n", config.("config.extend ZwWORD, :tagWORD", mod)]
}
[together, closing]
