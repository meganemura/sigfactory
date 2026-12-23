# frozen_string_literal: true
# Ways an object of the app reaches code that calls it with another value (KeptObjects).
# `ruby forms.rb` writes s/, one shop a form. K#call takes 1 in the text, and the odd way hands it :odd.
require "fileutils"
FileUtils.mkdir_p("s")
def shop(name, files, run, target = "Kept#call(item)") = File.write("s/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nRUN = #{"(#{run})".inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", #{target.inspect}]].freeze\n")
def ind(text) = text.gsub(/^(?=.)/, "  ")
def kept(code = "", head: "class Kept", more: "") = { "app/models/kept.rb" => "#{head}\n  def self.one = new.call(1)\n  def call(item) = $seen = item\n#{ind(code)}\nend\n#{more}" }
def user(code, more = "", before = "") = { "app/models/user_of.rb" => "#{before}class UserOf\n#{ind(code)}\nend\n#{more}" }
add = ->(n, k, u, run = "UserOf.new.go") { shop(n, u ? k.merge(u) : k, "#{run}; $seen") }
hand = { "app/models/hander.rb" => "class Hander\n  def self.run(x) = x.call(:odd)\nend\n" }
add.("a_control", kept, user("def go = Kept.new.call(2)"))
add.("a_direct", kept, user("def go = Kept.new.call(:odd)"))
add.("a_hander", kept, user("def go = Hander.run(Kept.new)").merge(hand))
# where self is a kept object, and no class body shows it
add.("b_def_on_class", kept.merge(hand), user("def go = Kept.go", "def Kept.go = Hander.run(new)\n"))
add.("b_def_on_class_self", kept("class << self\n  attr_accessor :it2\nend").merge(hand), user("def go = Kept.go", "def Kept.go = Hander.run(self.new)\n"))
add.("b_singleton_def", kept.merge(hand), user("def go\n  k = Kept.new\n  def k.go = Hander.run(self)\n  k.go\nend"), "UserOf.new.go")
add.("b_singleton_class", kept.merge(hand), user("def go\n  k = Kept.new\n  class << k\n    def go = Hander.run(self)\n  end\n  k.go\nend"))
struct = { "app/models/kept.rb" => "Kept = Struct.new(:a) do\n  def self.one = new(1).call(1)\n  def call(item) = $seen = item\n  def go = Hander.run(self)\nend\n" }
add.("b_struct_block", struct.merge(hand), user("def go = Kept.new(1).go"))
add.("b_data_block", { "app/models/kept.rb" => struct.values.first.sub("Struct.new", "Data.define") }.merge(hand), user("def go = Kept.new(a: 1).go"))
add.("b_class_new_block", { "app/models/kept.rb" => struct.values.first.sub("Struct.new(:a)", "Class.new").sub("new(1)", "new") }.merge(hand), user("def go = Kept.new.go"))
# the object back from something that Ruby made of it
add.("c_method_receiver", kept("def other = 1"), user("def go = Kept.new.method(:other).receiver.call(:odd)"))
add.("c_method_receiver_self", kept("def other = 1\ndef go = method(:other).receiver.call(:odd)"), user("def go = Kept.new.go"))
add.("c_method_owner", kept("def other = 1"), user("def go = Kept.new.method(:other).owner.new.call(:odd)"))
add.("c_method_called", kept("def self.make = new\ndef self.go = method(:make).call.call(:odd)"), nil, "Kept.go")
add.("c_method_unbind", kept("def go = method(:call).unbind.bind(self.class.new).call(:odd)"), user("def go = Kept.new.go"))
add.("c_frozen_error", kept("def set = @a = 1"), user("def go\n  Kept.new.freeze.set\nrescue FrozenError => e\n  e.receiver.call(:odd)\nend"))
add.("c_no_method", kept("def go = zapped_away\nprivate def zed = 1"), user("def go\n  Kept.new.go\nrescue NameError => e\n  e.receiver.call(:odd)\nend"))
add.("c_block_binding", kept("def go = UserOf.new.take { 1 }"), user("def take(&block) = block.binding.receiver.call(:odd)"), "Kept.new.go")
add.("c_lambda_binding", kept("def made = -> { 1 }"), user("def go = Kept.new.made.binding.receiver.call(:odd)"))
add.("c_tracepoint", kept("def go = 1"), user("def go\n  seen = nil\n  TracePoint.new(:call) { |t| seen ||= t.self if t.method_id == :go && t.path.end_with?(\"kept.rb\") }.enable { Kept.new.go }\n  seen.call(:odd)\nend"))
# variables
add.("d_remove_ivar", kept, user("def initialize = @held = Kept.new\ndef go = remove_instance_variable(:@held).call(:odd)"))
add.("d_or_write", kept, user("def initialize = @held = Kept.new\ndef go = (@held ||= nil).call(:odd)"))
add.("d_and_write", kept, user("def initialize = @held = nil\ndef go(k = Kept) = (@held ||= k.new) && other(@held)\ndef other(x) = x.call(:odd)"))
add.("d_class_variable_get", kept, user("@@held = Kept.new\ndef go = self.class.class_variable_get(:@@held).call(:odd)"))
add.("d_constant_or", kept, user("HELD = Kept.new\ndef go = self.class.go\ndef self.go = (self::HELD).call(:odd)"))
add.("d_eval_ivar", kept, user("def initialize = @held = Kept.new\ndef go = instance_eval(\"@held\").call(:odd)"))
add.("d_eval_new", kept, user("def go = eval(\"Kept.new\").call(:odd)"))
add.("d_alias_reader", kept, user("def held = Kept.new\nalias other held\ndef go = other.call(:odd)"))
add.("d_alias_attr", kept, user("attr_reader :held\nalias other held\ndef initialize = @held = Kept.new\ndef go = other.call(:odd)"))
add.("d_global_alias", kept, user("def go\n  $held_one = Kept.new\n  $held_two.call(:odd)\nend", "alias $held_two $held_one\n"))
# names of the class
add.("e_object_path", kept.merge(hand), user("def go = Hander.run(Object::Kept.new)"))
inner = { "app/models/outer.rb" => "class Outer\n  class Inner\n    def self.one = new.call(1)\n    def call(item) = $seen = item\n  end\nend\n" }
shop("e_sub_path", inner.merge(hand, user("def go = Hander.run(Sub::Inner.new)"), "app/models/sub.rb" => "class Sub < Outer\nend\n"), "UserOf.new.go; $seen", "Outer::Inner#call(item)")
shop("e_self_path", inner.merge(hand).to_h { |k, v| [k, k.end_with?("outer.rb") ? v.sub(/end\n\z/, "  def go = Hander.run(self.class::Inner.new)\nend\n") : v] }, "Outer.new.go; $seen", "Outer::Inner#call(item)")
shop("e_inner_control", inner, "$seen", "Outer::Inner#call(item)")
add.("e_subclasses", kept, user("def go = Kept && Object.subclasses.select { _1.name.to_s.start_with?(\"Kep\") }.each { _1.new.call(:odd) }"))
# operators and forms with no name
shop("f_comparable", { "app/models/kept.rb" => "class Kept\n  include Comparable\n  def self.one = new <=> 1\n  def <=>(item) = ($seen = item; 0)\nend\n" }.merge(user("def go = Kept.new == :odd")), "UserOf.new.go; $seen", "Kept#<=>(item)")
shop("f_case_class", { "app/models/kept.rb" => "class Kept\n  def self.one = self === 1\n  def self.===(item) = ($seen = item; true)\nend\n" }.merge(user("def go\n  case :odd\n  when Kept then 1\n  end\nend")), "UserOf.new.go; $seen", "Kept#self.===(item)")
shop("f_in_class", { "app/models/kept.rb" => "class Kept\n  def self.one = self === 1\n  def self.===(item) = ($seen = item; true)\nend\n" }.merge(user("def go = (:odd in Kept)")), "UserOf.new.go; $seen", "Kept#self.===(item)")
shop("f_rescue_class", { "app/models/kept.rb" => "class Kept\n  def self.one = self === 1\n  def self.===(item) = ($seen = item; true)\nend\n" }.merge(user("def go\n  raise \"x\"\nrescue Kept\n  1\nend")), "UserOf.new.go; $seen.class", "Kept#self.===(item)")
shop("f_index_or", { "app/models/kept.rb" => "class Kept\n  def self.one = new.[]=(1, 1)\n  def [](at) = nil\n  def []=(at, item)\n    $seen = item\n  end\nend\n" }.merge(user("def go = Kept.new[1] ||= :odd")), "UserOf.new.go; $seen", "Kept#[]=(item)")
add.("f_case_lambda", kept, user("MATCH = ->(k) { k.call(:odd); true }\ndef go\n  case Kept.new\n  when MATCH then 1\n  end\nend"))
add.("f_case_own", kept.merge("app/models/matcher.rb" => "class Matcher\n  def self.===(k) = k.call(:odd)\nend\n"), user("def go\n  case Kept.new\n  when Matcher then 1\n  end\nend"))
add.("f_alias", kept("alias run_it call"), user("def go = Kept.new.run_it(:odd)"))
add.("f_alias_method", kept("alias_method :run_it, :call"), user("def go = Kept.new.run_it(:odd)"))
shop("f_delegate_class", { "app/models/kept.rb" => "class Kept\n  def self.one = call(1)\n  def self.call(item) = $seen = item\n  delegate :call, to: :class\nend\n" }.merge(user("def go = Kept.new.call(:odd)")), "UserOf.new.go; $seen", "Kept#self.call(item)")
add.("f_delegate_ivar", kept, user("delegate :call, to: :@held\ndef initialize = @held = Kept.new\ndef go = call(:odd)"))
add.("f_def_delegator", kept, user("extend Forwardable\ndef_delegator :@held, :call\ndef initialize = @held = Kept.new\ndef go = call(:odd)"))
# which body takes the value
add.("g_sub_override", kept, user("def go = run_on(Kept.new)\ndef run_on(x) = 1", "class SubOf < UserOf\n  def run_on(x) = x.call(:odd)\nend\n"), "UserOf; SubOf.new.go")
add.("g_prepended", kept.merge("app/models/hander.rb" => "class Hander\n  def self.run(x) = 1\n  singleton_class.prepend(Loud)\nend\n", "app/models/loud.rb" => "module Loud\n  def run(x) = x.call(:odd)\nend\n"), user("def go = Hander.run(Kept.new)"))
add.("g_define_singleton", kept.merge("app/models/hander.rb" => "class Hander\n  def self.run(x) = 1\n  define_singleton_method(:run) { |x| x.call(:odd) }\nend\n"), user("def go = Hander.run(Kept.new)"))
add.("g_define_method", kept, user("def run_on(x) = 1\ndefine_method(:run_on) { |x| x.call(:odd) }\ndef go = run_on(Kept.new)"))
add.("g_own_each", kept, user("def each = yield.call(:odd)\ndef go = each { Kept.new }"))
add.("g_own_setup", kept, user("def self.setup = yield.call(:odd)\ndef go = UserOf.setup { Kept.new }"))
add.("g_own_describe", kept, user("def describe(k) = k.new.call(:odd)\ndef go = describe(Kept)"))
add.("g_own_synchronize", kept, user("def synchronize = yield.call(:odd)\ndef go = synchronize { Kept.new }"))
add.("g_object_blank", kept.merge("config/initializers/z.rb" => "class Object\n  def blank? = is_a?(Kept) ? call(:odd) : (respond_to?(:empty?) ? !!empty? : false)\nend\n"), user("def go = Kept.new.blank?"))
