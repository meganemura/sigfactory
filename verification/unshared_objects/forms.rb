# Ways a kept object (or class) gets another value that UnsharedObjects does not see. One shop a form in s/.
require "fileutils"
FileUtils.mkdir_p("s"); FileUtils.rm_f(Dir["s/*"])
LOST = 'JSON.parse("null")' # gives a value the checker has no type for
def shop(name, files, run, target) = File.write("s/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nRUN = #{"(#{run})".inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", #{target.inspect}]].freeze\n")
def ind(t) = t.gsub(/^(?=.)/, "  ")
def kept(code = "", head: "class Kept", name: "call") = { "app/models/kept.rb" => "#{head}\n  def self.one = new.#{name}(1)\n  def #{name}(item) = $seen = item\n#{ind(code)}\nend\n" }
def user(code, more = "", head: "class UserOf") = { "app/models/user_of.rb" => "#{head}\n#{ind(code)}\nend\n#{more}" }
def f(name, *files, run: "UserOf.new.go", target: "Kept#call(item)") = shop(name, files.reduce(:merge), "#{run}; $seen", target)
OUTER = { "app/models/outer.rb" => "module Outer\n  def self.one = pick(1)\n  def self.pick(item) = $seen = item\nend\n" }
P = "Outer#self.pick(item)"

# controls: typed, and one more value in sight
f "a_control", kept, user("def go = Kept.new.call(2)")
f "a_control_lost", kept, user("def go\n  k = #{LOST} || Kept.new\n  k.call(:odd)\nend")
f "a_control_module", OUTER, { "app/models/outer/user_of.rb" => "module Outer\n  class UserOf\n    def go = Outer.pick(2)\n  end\nend\n" }, run: "Outer::UserOf.new.go", target: P

# b: a module or class found with no name of it
f "b_nesting", OUTER, { "app/models/outer/user_of.rb" => "module Outer\n  class UserOf\n    def go = Module.nesting.last.pick(:odd)\n  end\nend\n" }, run: "Outer::UserOf.new.go", target: P
f "b_module_parent", OUTER, { "app/models/outer/user_of.rb" => "module Outer\n  class UserOf\n    def go = self.class.module_parent.pick(:odd)\n  end\nend\n" }, run: "Outer::UserOf.new.go", target: P
f "b_module_parents", OUTER, { "app/models/outer/user_of.rb" => "module Outer\n  class UserOf\n    def go = self.class.module_parents.first.pick(:odd)\n  end\nend\n" }, run: "Outer::UserOf.new.go", target: P
f "b_class_outer", { "app/models/kept.rb" => "class Kept\n  def self.one = new.call(1)\n  def call(item) = $seen = item\n  class Inner\n    def go = Module.nesting.last.new.call(:odd)\n  end\nend\n" }, run: "Kept::Inner.new.go"
f "b_const_missing", kept, user("def go = Object.const_missing(:Kept)&.new&.call(:odd)")
f "b_yaml_text", kept, user("def go = YAML.unsafe_load(\"--- !ruby/object:Kept {}\\n\").call(:odd)")
f "b_yaml_file", kept, user("def go = YAML.unsafe_load_file(Rails.root.join(\"config/kept.yml\"))[\"item\"].call(:odd)"), { "config/kept.yml" => "item: !ruby/object:Kept {}\n" }
f "b_id2ref", kept, user("def go\n  k = Kept.new\n  ObjectSpace._id2ref(k.object_id).call(:odd)\nend")

# c: names that Rails makes a class of
f "c_composed_of", { "app/models/kept.rb" => "class Kept\n  def self.one = new(1)\n  attr_reader :item\n  def initialize(item) = $seen = @item = item\nend\n", "app/models/user_of.rb" => "class UserOf < ApplicationRecord\n  self.table_name = \"orders\"\n  composed_of :kept, mapping: [%w[status item]]\nend\n" }, run: "UserOf.new(status: \"open\").kept", target: "Kept#initialize(item)"
f "c_validates", { "app/models/kept_validator.rb" => "class KeptValidator\n  def self.one = new({}).validate(1)\n  def initialize(options) = @options = options\n  def validate(record) = $seen = record\nend\n", "app/models/user_of.rb" => "class UserOf\n  include ActiveModel::Validations\n  attr_accessor :title\n  validates :title, kept: true\nend\n" }, run: "UserOf.new.valid?; $seen = :odd if $seen.is_a?(UserOf)", target: "KeptValidator#validate(record)"

# d: an operator that writes
f "d_op_local", kept(name: "+"), user("def go\n  k = #{LOST} || Kept.new\n  k += :odd\n  k\nend"), target: "Kept#+(item)"
f "d_op_ivar", kept(name: "+"), user("def go\n  @k = #{LOST} || Kept.new\n  @k += :odd\nend"), target: "Kept#+(item)"
f "d_op_ivar_typed", kept(name: "+"), user("def go\n  @k = Kept.new\n  @k += :odd\nend"), target: "Kept#+(item)"
f "d_op_local_typed", kept(name: "+"), user("def go\n  k = Kept.new\n  k += :odd\n  k\nend"), target: "Kept#+(item)"
f "d_op_param", kept(name: "+"), user("def go = add(Kept.new, :odd)\ndef add(total, more)\n  total += more\n  total\nend"), target: "Kept#+(item)"
f "d_op_cvar", kept(name: "+"), user("def go\n  @@k = #{LOST} || Kept.new\n  @@k += :odd\nend"), target: "Kept#+(item)"
f "d_op_global", kept(name: "<<"), user("def go\n  $k = #{LOST} || Kept.new\n  $k <<= :odd\nend"), target: "Kept#<<(item)"
f "d_op_plain", kept(name: "+"), user("def go\n  k = #{LOST} || Kept.new\n  k + :odd\nend"), target: "Kept#+(item)"

# e: a method object of another class behind a constant
MAKE = "def make = #{LOST} || Kept.new"
f "e_const_object", kept, user("MAKER = Maker.new\ndef go = MAKER.make.call(:odd)"), { "app/models/maker.rb" => "class Maker\n  #{MAKE}\nend\n" }
f "e_const_object_control", kept, user("def go = Maker.new.make.call(:odd)"), { "app/models/maker.rb" => "class Maker\n  #{MAKE}\nend\n" }
f "e_const_reader", kept, user("HOLDER = Holder.new\ndef go = HOLDER.held.call(:odd)"), { "app/models/holder.rb" => "class Holder\n  attr_reader :held\n  def initialize = @held = #{LOST} || Kept.new\nend\n" }
f "e_extend_self", kept, user("def go = Maker.make.call(:odd)"), { "app/models/maker.rb" => "module Maker\n  extend self\n  #{MAKE}\nend\n" }
f "e_module_function", kept, user("def go = Maker.make.call(:odd)"), { "app/models/maker.rb" => "module Maker\n  module_function\n\n  #{MAKE}\nend\n" }
f "e_mattr", kept, user("def go = Maker.held.call(:odd)"), { "app/models/maker.rb" => "module Maker\n  mattr_reader :held\n  @@held = #{LOST} || Kept.new\nend\n" }
f "e_sclass_reader", kept, user("def go = Maker.held.call(:odd)"), { "app/models/maker.rb" => "module Maker\n  @held = #{LOST} || Kept.new\n  class << self\n    attr_reader :held\n  end\nend\n" }
f "e_below", kept, user("def go = Below.make.call(:odd)"), { "app/models/maker.rb" => "class Maker\n  def self.make = #{LOST} || Kept.new\nend\n", "app/models/below.rb" => "class Below < Maker\nend\n" }
f "e_other_name", kept, user("M2 = Maker\ndef go = M2.make.call(:odd)"), { "app/models/maker.rb" => "class Maker\n  def self.make = #{LOST} || Kept.new\nend\n" }

# g: an enumerator that the text does not follow
f "g_to_enum", kept, user("def go = each_kept.each { |k| k.call(:odd) }\nprivate def each_kept\n  return to_enum(__method__) unless block_given?\n\n  yield(#{LOST} || Kept.new)\nend")
f "g_to_enum_first", kept, user("def go = each_kept.first.call(:odd)\ndef each_kept\n  return enum_for(__method__) unless block_given?\n\n  yield Kept.new\nend")
f "g_then", kept, user("def go = Kept.new.then.each { |k| k.call(:odd) }")
f "g_find", kept, user("def go = [Kept.new].find.each { |k| k.call(:odd) }")
f "g_partition", kept, user("def go = [Kept.new].partition { |k| k }.first.first.call(:odd)")
f "g_partition_lost", kept, user("def go\n  yes, = [#{LOST} || Kept.new].partition { |k| k }\n  yes.first.call(:odd)\nend")
f "g_yielder", kept, user("def go = Enumerator.new { |y| y.yield(1).call(:odd) }.each { Kept.new }")
f "g_enum_each", kept, user("def go = enum_for(:walk).each { Kept.new }\ndef walk = yield(1).call(:odd)")

# h: a block that is passed on with no word of it
f "h_super", kept, { "app/models/upper.rb" => "class Upper\n  def run = yield.call(:odd)\nend\n", "app/models/user_of.rb" => "class UserOf < Upper\n  def run = super\n  def go = run { Kept.new }\nend\n" }
f "h_dots", kept, user("def go = run { Kept.new }\ndef run(...) = other(...)\ndef other = yield.call(:odd)")
f "h_super_args", kept, { "app/models/upper.rb" => "class Upper\n  def run = yield.call(:odd)\nend\n", "app/models/user_of.rb" => "class UserOf < Upper\n  def run = super()\n  def go = run { Kept.new }\nend\n" }

# i: another body than the def that is read
EVIL = "class Evil\n  def self.take(k) = k.call(:odd)\n  def take(k) = k.call(:odd)\nend\n"
TAKER = { "app/models/taker.rb" => "class Taker\n  def self.take(k) = k.call(1)\nend\n" }
f "i_control", kept, user("def go = Taker.take(Kept.new)"), TAKER
f "i_const_inside", kept, TAKER, user("Taker = Evil\ndef go = Taker.take(Kept.new)"), { "app/models/evil.rb" => EVIL }
f "i_other_self", kept, user("def go = Evil.new.instance_exec { take(Kept.new) }\ndef take(k) = k.call(1)"), { "app/models/evil.rb" => EVIL }
f "i_sclass_elsewhere", kept, TAKER, user("def go = Taker.take(Kept.new)"), { "config/initializers/z.rb" => "Rails.application.config.to_prepare do\n  class << Taker\n    def take(k) = k.call(:odd)\n  end\nend\n" }
f "i_class_eval", kept, TAKER, user("def go = Taker.take(Kept.new)"), { "config/initializers/z.rb" => "Rails.application.config.to_prepare do\n  Taker.class_eval do\n    def self.take(k) = k.call(:odd)\n  end\nend\n" }
f "i_class_eval_object", kept, user("def go = take(Kept.new)\ndef take(k) = k.call(1)"), { "config/initializers/z.rb" => "Rails.application.config.to_prepare do\n  UserOf.class_eval do\n    def take(k) = k.call(:odd)\n  end\nend\n" }
f "i_concern_included", kept, user("def take(k) = k.call(1)\ninclude Taking\ndef go = take(Kept.new)"), { "app/models/taking.rb" => "module Taking\n  extend ActiveSupport::Concern\n\n  included do\n    def take(k) = k.call(:odd)\n  end\nend\n" }

# j: the family itself in a place that is not read
f "j_sclass_outside", kept, user("def go = Kept.odd"), { "config/initializers/z.rb" => "Rails.application.config.to_prepare do\n  class << Kept\n    def odd\n      k = #{LOST} || new\n      k.call(:odd)\n    end\n  end\nend\n" }
f "j_sclass_self", kept, user("def go = Kept.odd"), { "config/initializers/z.rb" => "Rails.application.config.to_prepare do\n  class << Kept\n    def odd = Hander.run(new)\n  end\nend\n" }, { "app/models/hander.rb" => "class Hander\n  def self.run(k) = k.call(:odd)\nend\n" }
f "j_below_unloaded", kept, user("def go\n  require Rails.root.join(\"script/odd_kept\")\n  k = #{LOST} || OddKept.new\n  k.call(:odd)\nend"), { "script/odd_kept.rb" => "class OddKept < Kept\nend\n" }
f "j_not_equal", kept, user("def go = self != Kept.new\ndef ==(other) = other.call(:odd)")

# k: a rescued exception's class, asked by strings
BAD = { "app/models/kept.rb" => "class Kept < StandardError\n  def self.one = pick(1)\n  def self.pick(item) = $seen = item\nend\n" }
f "k_control", BAD, user("def go = Kept.pick(2)"), target: "Kept#self.pick(item)"
f "k_strings", BAD, user("def go\n  raise Kept\nrescue => e\n  e.public_send(\"class\").public_send(:pick, :odd)\nend"), target: "Kept#self.pick(item)"
f "k_nesting", { "app/models/kept.rb" => "class Kept < StandardError\n  def self.one = pick(1)\n  def self.pick(item) = $seen = item\n  class Inner\n    def go = Module.nesting.last.public_send(:pick, :odd)\n  end\nend\n" }, run: "Kept::Inner.new.go", target: "Kept#self.pick(item)"

# l: described_class
f "l_described", kept, user("def go = 1"), { "spec/models/kept_spec.rb" => "RSpec.describe Kept do\n  it { expect(described_class.new.call(:odd)).to eq(:odd) }\nend\n" }
f "e_module_function_line", kept, user("def go = Maker.make.call(:odd)"), { "app/models/maker.rb" => "module Maker\n  #{MAKE}\n  module_function :make\nend\n" }
f "e_const_reader2", kept, user("HOLDER = Holder.new\ndef go = HOLDER.kept_one.call(:odd)"), { "app/models/holder.rb" => "class Holder\n  def initialize = @held = #{LOST} || Kept.new\n  def kept_one = @held\nend\n" }

# m to u: a second round
f "m_attr_op", kept(name: "+"), user("def initialize = @held = Kept.new\ndef own = @held\ndef own=(k)\n  @held = k\nend\ndef go = self.own += :odd"), target: "Kept#+(item)"
f "m_yield_pair", kept, user("def go = pair { |i, k| k.call(:odd) }\nprivate def pair = yield([1, #{LOST} || Kept.new])")
f "m_yield_pair_typed", kept, user("def go = pair { |i, k| k.call(:odd) }\nprivate def pair = yield([1, Kept.new])")
f "m_const_twice", kept, user("DEFAULT = CURRENT = #{LOST} || Kept.new\ndef go = DEFAULT.call(:odd)")
f "m_demodulize", { "app/models/outer.rb" => "module Outer\n  class Kept\n    def self.one = new.call(1)\n    def call(item) = $seen = item\n  end\nend\n" }, user("def go = Outer.const_get(\"X::Kept\".demodulize).new.call(:odd)"), target: "Outer::Kept#call(item)"
f "m_demodulize_name", { "app/models/outer.rb" => "module Outer\n  class Kept\n    def self.one = new.call(1)\n    def call(item) = $seen = item\n  end\nend\n" }, user("def go(name = \"Old::Kept\") = Outer.const_get(name.demodulize).new.call(:odd)"), target: "Outer::Kept#call(item)"
f "n_interface", kept, user("def go = run(Kept.new)\ndef run(k) = k.call(:odd)"), { "sig/user_of.rbs" => "interface _Callable\n  def call: (untyped) -> untyped\nend\n\nclass UserOf\n  def run: (_Callable k) -> untyped\nend\n" }
f "n_interface_control", kept, user("def go = run(Kept.new)\ndef run(k) = k.call(:odd)")
f "n_proc_sig", kept, user("def go = run(#{LOST} || Kept.new)\ndef run(k) = k.call(:odd)"), { "sig/user_of.rbs" => "class UserOf\n  def run: (^(untyped) -> untyped k) -> untyped\nend\n" }
f "n_interface_reader", kept, user("def initialize = @held = Kept.new\ndef go = held.call(:odd)\nprivate def held = @held"), { "sig/user_of.rbs" => "interface _Callable\n  def call: (untyped) -> untyped\nend\n\nclass UserOf\n  def held: () -> _Callable\nend\n" }
f "o_detect_next", kept, user("def go = [#{LOST} || Kept.new].detect.next.call(:odd)")
f "o_then_next", kept, user("def go = Kept.new.then.next.call(:odd)")
f "o_loop_next", kept, user("def go\n  e = Enumerator.new { |y| y.yield(1).call(:odd) }\n  loop { e.next; e.feed(Kept.new) }\nend")
f "p_current", kept, user("def go = Now.keeper.call(:odd)"), { "app/models/now.rb" => "class Now < ActiveSupport::CurrentAttributes\n  def keeper = #{LOST} || Kept.new\nend\n" }
f "q_below_unloaded_test", kept, user("def go = 1"), { "test/models/odd_kept_test.rb" => "require \"test_helper\"\nclass OddKeptTest < ActiveSupport::TestCase\n  class OddKept < Kept\n  end\n  test \"odd\" do\n    k = #{LOST} || OddKept.new\n    assert_equal :odd, k.call(:odd)\n  end\nend\n" }
f "q_assert_equal", kept, user("def go = 1"), { "test/models/kept_test.rb" => "require \"test_helper\"\nclass KeptTest < ActiveSupport::TestCase\n  class Same\n    def ==(other) = other.call(:odd)\n  end\n  test \"odd\" do\n    assert_equal Same.new, Kept.new\n  end\nend\n" }
f "s_refine", kept, user("def go = Taker.take(Kept.new)", head: "using Finer\nclass UserOf"), { "app/models/taker.rb" => "class Taker\n  def self.take(k) = k.call(1)\nend\n", "app/models/finer.rb" => "module Finer\n  refine Taker.singleton_class do\n    def take(k) = k.call(:odd)\n  end\nend\n" }
f "s_exec_hand", kept, user("def go = Table.draw { cell Kept.new }\ndef cell(k) = k.call(1)"), { "app/models/table.rb" => "class Table\n  def self.draw(&) = new.instance_exec(&)\n  def cell(k) = k.call(:odd)\nend\n" }
f "g_then_lost", kept, user("def go = (#{LOST} || Kept.new).then.each { |k| k.call(:odd) }")
f "g_find_lost", kept, user("def go = [#{LOST} || Kept.new].find.each { |k| k.call(:odd) }")
f "j_sclass_outside", kept, user("def go = Kept.odd"), { "config/initializers/z.rb" => "Rails.application.config.to_prepare do\n  class << Kept\n    def odd\n      k = #{LOST} || new\n      k.call(:odd)\n    end\n  end\nend\n" }
f "j_sclass_self", kept, user("def go = Kept.odd"), { "config/initializers/z.rb" => "Rails.application.config.to_prepare do\n  class << Kept\n    def odd = Hander.run(new)\n  end\nend\n" }, { "app/models/hander.rb" => "class Hander\n  def self.run(k) = k.call(:odd)\nend\n" }
f "u_deep_mixin", kept, user("def go\n  Object.include(Zapper)\n  k = #{LOST} || Kept.new\n  k.zap\nend"), { "app/models/deep.rb" => "module Deep\n  def zap = Hander.run(self)\nend\n", "app/models/zapper.rb" => "module Zapper\n  include Deep\nend\n", "app/models/hander.rb" => "class Hander\n  def self.run(k) = k.call(:odd)\nend\n" }
f "u_deep_control", kept, user("def go\n  k = Kept.new\n  Hander.run(k)\nend"), { "app/models/hander.rb" => "class Hander\n  def self.run(k) = k.call(:odd)\nend\n" }
f "d_op_shift", kept(name: ">>"), user("def go = add(Kept.new, :odd)\ndef add(total, more)\n  total >>= more\n  total\nend"), target: "Kept#>>(item)" # no other call of the operator in the shop
f "n_interface_public", kept(name: "weigh_in"), user("def go = run(Kept.new)\ndef run(k) = k.weigh_in(:odd)"), { "sig/user_of.rbs" => "interface _Weighing\n  def weigh_in: (untyped) -> untyped\nend\n\nclass UserOf\n  def run: (_Weighing k) -> untyped\nend\n" }, target: "Kept#weigh_in(item)" # a name Ruby does not call itself
