# ruby forms_second.rb: writes the forms of the second round to n2/, one shop a form. Each reaches the class by a way that
# the follower may not list, and then sends it a name that no call spells beside it (MSG).
require "fileutils"; FileUtils.mkdir_p("n2")
KEPT = "class Kept\n  def weigh_in(item) = $seen = item\n  def me = self\nend\n"
def n(name, go, more = {}, kept: KEPT, run: "UserOf.new.go")
  w = { "app/models/kept.rb" => kept, "app/models/user_of.rb" => "class UserOf\n  MSG = [:weigh_in, :odd].freeze\n  def plain = Kept.new.weigh_in(1)\n" + go.gsub(/^/, "  ") + "\nend\n" }.merge(more)
  File.write("n2/#{name}_shop_cases.rb", "SHOP = #{{ "write" => w }.inspect}.freeze\nRUN = #{run.inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", \"Kept#weigh_in(item)\"]].freeze\n")
end
S = "public_send(*MSG)"

n "z_control", "def go = 1"
n "z_direct", "def go = Kept.new.#{S}"
n "l_map_constantize", "def go = %w[kept].map(&:classify).map(&:constantize).map { |k| k.new.#{S} }.first"
n "l_const_get_send", "def go = Object.public_send(:const_get, \"kept\".classify).new.#{S}"
n "l_const_get_method", "def go = Object.method(:const_get).call(\"kept\".classify).new.#{S}"
n "l_on_load", "def go\n  plain\n  FOUND.last.new.#{S}\nend", { "config/initializers/z.rb" => "FOUND = []\nRails.autoloaders.main.on_load { |path, value, _| FOUND << value if path.size == 4 }\n" }
n "l_subclasses_send", "def go = [Object].flat_map(&:subclasses).find { |k| k.name.to_s.size == 4 && k.name.start_with?(\"Kep\") }.new.#{S}", {}, run: "(Kept; UserOf.new.go)"
n "l_eval_send", "def go = Kernel.public_send(:eval, \"kept\".classify).new.#{S}"
n "l_erb", "def go = ERB.new(\"<% $z = \#{'kept'.classify}.new %>\").result && $z.#{S}"
n "v_receiver", "def go\n  Kept.new.missing\nrescue NoMethodError => e\n  [e].map(&:receiver).first.#{S}\nend"
n "v_ivar_get", "def go\n  @kept = Kept.new\n  instance_variables.map { |v| instance_variable_get(v) }.first.#{S}\nend"
n "v_ivar_get_holder", "def go\n  h = Holder.new\n  h.instance_variables.map { |v| h.instance_variable_get(v) }.first.#{S}\nend", { "app/models/holder.rb" => "class Holder\n  def initialize = @kept = Kept.new\nend\n" }
n "v_struct", "Pair = Struct.new(:one)\ndef go = Pair.new(Kept.new).to_a.first.#{S}"
n "v_struct_kw", "Pair = Struct.new(:one, keyword_init: true)\ndef go = Pair.new(one: Kept.new).values.first.#{S}"
n "v_data", "Pair = Data.define(:one)\ndef go = Pair.new(one: Kept.new).to_h.values.first.#{S}"
n "v_throw", "def go = catch(:done) { throw :done, Kept.new }.#{S}"
n "v_thread_current", "def go\n  Thread.current[:one] = Kept.new\n  Thread.current[:one].#{S}\nend"
n "v_thread_value", "def go = Thread.new { Kept.new }.value.#{S}"
n "v_fiber", "def go = Fiber.new { Fiber.yield(Kept.new) }.resume.#{S}"
n "v_fiber_end", "def go = Fiber.new { Kept.new }.resume.#{S}"
n "v_queue", "def go\n  q = Queue.new\n  q << Kept.new\n  q.pop.#{S}\nend"
n "v_raise", "class Bad < StandardError\n  attr_reader :one\n  def initialize(one) = @one = one\nend\ndef go\n  raise Bad.new(Kept.new)\nrescue Bad => e\n  e.one.#{S}\nend"
n "v_raise_two", "class Bad < StandardError\n  attr_reader :one\n  def initialize(one) = @one = one\nend\ndef go\n  raise Bad, Kept.new\nrescue StandardError => e\n  e.one.#{S}\nend"
n "v_lambda", "def go\n  make = -> { Kept.new }\n  make.call.#{S}\nend"
n "v_lambda_dot", "def go\n  make = -> { Kept.new }\n  make.().#{S}\nend"
n "v_lambda_index", "def go\n  make = proc { Kept.new }\n  make[].#{S}\nend"
n "v_lambda_yield", "def go = run(&-> { Kept.new })\ndef run = yield.#{S}"
n "v_compose", "def go\n  make = -> { Kept.new }\n  (make >> ->(k) { k.#{S} }).call\nend"
n "v_const_lambda", "MAKE = -> { Kept.new }\ndef go = MAKE.call.#{S}"
n "v_method_new", "def go = Kept.method(:new).call.#{S}"
n "v_method_make", "def go = method(:make).call.#{S}\ndef make = Kept.new"
n "v_method_map", "def go = [1].map(&method(:make)).first.#{S}\ndef make(_) = Kept.new"
n "v_define_method", "define_method(:make) { Kept.new }\ndef go = make.#{S}"
n "v_produce", "def go = Enumerator.produce(Kept.new) { |k| k }.first.#{S}"
n "v_array_new", "def go = Array.new(1) { Kept.new }.first.#{S}"
n "v_array_fill", "def go = Array.new(1, Kept.new).first.#{S}"
n "v_hash_new", "def go = Hash.new { |h, k| h[k] = Kept.new }[1].#{S}"
n "v_pattern", "def go\n  case [Kept.new]\n  in [k] then k.#{S}\n  end\nend"
n "v_pattern_hash", "def go\n  case { a: Kept.new }\n  in { a: k } then k.#{S}\n  end\nend"
n "v_rightward", "def go\n  Kept.new => k\n  k.#{S}\nend"
n "v_multi", "def go\n  a, _b = Kept.new, 1\n  a.#{S}\nend"
n "v_break", "def go = loop { break Kept.new }.#{S}"
n "v_break_while", "def go\n  k = while true do break Kept.new end\n  k.#{S}\nend"
n "v_rescue_mod", "def go = (Integer(\"x\") rescue Kept.new).#{S}"
n "v_ensure", "def make\n  Kept.new\nensure\n  1\nend\ndef go = make.#{S}"
n "v_default", "def go = run\ndef run(k = Kept.new) = k.#{S}"
n "v_default_key", "def go = run\ndef run(k: Kept.new) = k.#{S}"
n "v_alias", "def make = Kept.new\nalias other make\ndef go = other.#{S}"
n "v_for", "def go\n  for k in [Kept.new] do r = k.#{S} end\n  r\nend"
n "v_super", "def go = Lower.new.make", { "app/models/upper.rb" => "class Upper\n  def make = Kept.new\nend\n", "app/models/lower.rb" => "class Lower < Upper\n  def make = super.public_send(*UserOf::MSG)\nend\n" }
n "v_yield_result", "def go = run { Kept.new }\ndef run = yield.#{S}"
n "v_block_call", "def go = run { Kept.new }\ndef run(&b) = b.call.#{S}"
n "v_block_kept", "def go\n  keep { Kept.new }\n  @b.call.#{S}\nend\ndef keep(&b) = @b = b"
n "v_me", "def go = Kept.new.me.#{S}"
n "v_const_set", "def go\n  Object.const_set(:ZED, Kept) unless defined?(ZED)\n  ZED.new.#{S}\nend"
n "v_ivar_set", "def go\n  instance_variable_set(:@one, Kept.new)\n  @one.#{S}\nend"
n "v_shorthand", "def go\n  k = Kept.new\n  run(k:)\nend\ndef run(**all) = all.values.first.#{S}"
n "v_rest", "def go = run(Kept.new)\ndef run(*all) = all.first.#{S}"
n "v_dots", "def go = run(Kept.new)\ndef run(...) = last(...)\ndef last(k) = k.#{S}"
n "v_anon_rest", "def go = run(Kept.new)\ndef run(*) = last(*)\ndef last(k) = k.#{S}"
n "v_set", "def go = Set[Kept.new].first.#{S}"
n "v_flatten", "def go = [[Kept.new]].flatten.first.#{S}"
n "v_in_order", "def go = [[1, Kept.new]].each { |i, k| @r = k.#{S} } && @r"
n "v_attr", "attr_accessor :one\ndef go\n  self.one = Kept.new\n  one.#{S}\nend"
n "v_attr_other", "def go\n  h = Holder.new\n  h.one = Kept.new\n  h.public_send(:one).#{S}\nend", { "app/models/holder.rb" => "class Holder\n  attr_accessor :one\nend\n" }
n "v_attr_words", "def go\n  h = Holder.new\n  h.one = Kept.new\n  Holder::ALL.map { |n| h.public_send(n) }.first.#{S}\nend", { "app/models/holder.rb" => "class Holder\n  ALL = [\"on\" + \"e\"].freeze\n  attr_accessor :one\nend\n" }
n "v_index_def", "def go\n  h = Holder.new\n  h[:a] = Kept.new\n  h[:a].#{S}\nend", { "app/models/holder.rb" => "class Holder\n  def [](k) = @all[k]\n  def []=(k, v)\n    (@all ||= {})[k] = v\n  end\nend\n" }
n "v_op_def", "def go = (Holder.new + 1).#{S}", { "app/models/holder.rb" => "class Holder\n  def +(o) = Kept.new\nend\n" }
n "v_op_write", "def go\n  h = Holder.new\n  h += 1\n  h.#{S}\nend", { "app/models/holder.rb" => "class Holder\n  def +(o) = Kept.new\nend\n" }
n "v_op_not", "def go = (!Holder.new).#{S}", { "app/models/holder.rb" => "class Holder\n  def ! = Kept.new\nend\n" }
n "v_to_proc", "def go = [1].map(&Holder.new).first.#{S}", { "app/models/holder.rb" => "class Holder\n  def to_proc = ->(_) { Kept.new }\nend\n" }
n "v_each", "def go = Holder.new.first.#{S}", { "app/models/holder.rb" => "class Holder\n  include Enumerable\n  def each = yield(Kept.new)\nend\n" }
n "v_to_ary", "def go\n  a, _ = Holder.new\n  a.#{S}\nend", { "app/models/holder.rb" => "class Holder\n  def to_ary = [Kept.new, 1]\nend\n" }
n "v_deconstruct", "def go\n  case Holder.new\n  in { one: } then one.#{S}\n  end\nend", { "app/models/holder.rb" => "class Holder\n  def deconstruct_keys(_) = { one: Kept.new }\nend\n" }
n "v_missing", "def go = Holder.new.anything.#{S}", { "app/models/holder.rb" => "class Holder\n  def method_missing(*) = Kept.new\n  def respond_to_missing?(*) = true\nend\n" }
n "v_coerce", "def go = (1 + Holder.new).#{S}", { "app/models/holder.rb" => "class Holder\n  def coerce(o) = [self, o]\n  def +(o) = Kept.new\nend\n" }
n "v_memo_hash", "def go\n  cache = {}\n  cache.fetch(:a) { cache[:a] = Kept.new }\n  cache[:a].#{S}\nend"
n "v_cond_assign", "def go\n  (k = Kept.new) && 1\n  k.#{S}\nend"
n "v_registry", "def go = Registry.fetch(:one).#{S}", { "app/models/registry.rb" => "class Registry\n  ALL = { one: Kept }.freeze\n  def self.fetch(name) = ALL.fetch(name).new\nend\n" }
n "v_registry_class", "def go = Registry::ALL.values.first.new.#{S}", { "app/models/registry.rb" => "class Registry\n  ALL = { one: Kept }.freeze\nend\n" }
n "v_current", "def go\n  Now.one = Kept.new\n  Now.instance.attributes.values.first.#{S}\nend", { "app/models/now.rb" => "class Now < ActiveSupport::CurrentAttributes\n  attribute :one\nend\n" }
n "v_mattr_vars", "def go\n  Maker.one\n  Maker.class_variable_get(Maker.class_variables.first).#{S}\nend", { "app/models/maker.rb" => "class Maker\n  def self.one = @@one = Kept.new\nend\n" }
n "v_global_vars", "def go\n  $zz = Kept.new\n  eval(global_variables.find { |g| g.size == 3 && g.to_s.end_with?(\"zz\") }.to_s).#{S}\nend"
n "v_included_late", "def go\n  [Kept].each { |k| k.include(Zapper) }\n  Kept.new.zap\nend", { "app/models/zapper.rb" => "module Zapper\n  def zap = public_send(*UserOf::MSG)\nend\n" }
n "v_inherited", "def go\n  plain\n  Upper.seen.last.new.#{S}\nend", { "app/models/upper.rb" => "class Upper\n  def self.seen = @@seen\n  def self.inherited(k)\n    super\n    (@@seen ||= []) << k\n  end\nend\n" }, kept: KEPT.sub("Kept", "Kept < Upper")
n "v_inherited_lib", "def go\n  plain\n  SEEN.last.new.#{S}\nend", { "config/initializers/z.rb" => "SEEN = []\nmodule Noted\n  def inherited(k) = (super; SEEN << k if k.name.to_s.size == 4)\nend\nClass.prepend(Noted)\n" }
n "v_method_added", "def go\n  plain\n  SEEN.last.new.#{S}\nend", { "config/initializers/z.rb" => "SEEN = []\nmodule Noted\n  def method_added(n) = (super; SEEN << self if n == :me)\nend\nModule.prepend(Noted)\n" }
n "v_new_hook", "def go\n  Kept.new\n  SEEN.last.#{S}\nend", { "config/initializers/z.rb" => "SEEN = []\nmodule Noted\n  def initialize(*) = (super(); SEEN << self if self.class.name.to_s.size == 4)\nend\nObject.prepend(Noted)\n" }
n "v_object_def", "def go = Kept.new.zap", { "config/initializers/z.rb" => "class Object\n  def zap = public_send(*UserOf::MSG)\nend\n" }
n "v_object_eval", "def go = Kept.new.zap", { "config/initializers/z.rb" => "Object.class_eval do\n  def zap = public_send(*UserOf::MSG)\nend\n" }
n "v_object_define", "def go = Kept.new.zap", { "config/initializers/z.rb" => "Object.define_method(:zap) { public_send(*UserOf::MSG) }\n" }
n "v_kernel_same", "def go = Kept.new.presence.#{S}"
n "v_inspect", "def go = Kept.new.to_s", { }, kept: "class Kept\n  def weigh_in(item) = $seen = item\n  def to_s = public_send(*UserOf::MSG).to_s\nend\n"
n "v_self_send", "def go = Kept.new.step", { }, kept: "class Kept\n  def weigh_in(item) = $seen = item\n  def step = public_send(*UserOf::MSG)\nend\n"
n "v_self_method", "def go = Kept.new.step", { }, kept: "class Kept\n  def weigh_in(item) = $seen = item\n  def step = method(UserOf::MSG.first).call(:odd)\nend\n"
n "v_public_method", "def go = Kept.new.public_method(MSG.first).call(:odd)"
n "v_instance_method", "def go = Kept.instance_method(MSG.first).bind(Kept.new).call(:odd)"
n "v_instance_method_unspelled", "def go = Kept.instance_method(MSG.first).owner.new.#{S}"

OUT = { "app/models/kept.rb" => "class Kept\n  def weigh_in(item) = $seen = item\n  def me = self\nend\n", "app/models/outer.rb" => "module Outer\n  def self.one = weigh_in(1)\n  def self.weigh_in(item) = $seen = item\n  def zip = 1\nend\n" }
PK = "public_send(*PICK)"
mod = ->(name, go, more = {}) { n name, go, OUT.merge(more); f = "n2/#{name}_shop_cases.rb"; t = File.read(f).sub("Kept#weigh_in(item)", "Outer#self.weigh_in(item)").gsub("MSG = [:weigh_in, :odd].freeze", "PICK = [:weigh_in, :odd].freeze"); File.write(f, t) }
mod.("m_control", "def go = 1")
mod.("m_included_modules", "include Outer\ndef go = UserOf.included_modules.first.#{PK}")
mod.("m_ancestors", "include Outer\ndef go = self.class.ancestors[1].#{PK}")
mod.("m_ancestors_other", "def go = Taker.ancestors[1].#{PK}", { "app/models/taker.rb" => "class Taker\n  include Outer\nend\n" })
mod.("m_owner", "include Outer\ndef go = method(:zip).owner.#{PK}")
mod.("m_map_parent", "def go = [Outer::Inner].map(&:module_parent).first.#{PK}", { "app/models/outer/inner.rb" => "class Outer::Inner\nend\n" })
mod.("m_parent_other", "def go = Taker.new.up.#{PK}", { "app/models/outer/taker.rb" => "class Outer::Taker\nend\n", "app/models/taker.rb" => "class Taker\n  def up = Outer::Taker.name.deconstantize.then { |x| Object.public_send(:const_get, x) }\nend\n" })
n "l_polymorphic", "def go = Order.polymorphic_class_for(\"kept\".classify).new.#{S}"
n "l_inflector", "def go = ActiveSupport::Inflector.public_send(:constantize, \"kept\".classify).new.#{S}"
n "l_alias", "def go = \"kept\".classify.to_k.new.#{S}", { "config/initializers/z.rb" => "class String\n  alias_method :to_k, :constantize\nend\n" }
n "l_then", "def go = \"kept\".classify.then(&Object.method(:const_get)).new.#{S}"
n "l_try", "def go = \"kept\".classify.try(:safe_constantize).new.#{S}"
n "l_yaml", "def go = YAML.unsafe_load(\"--- !ru\" + \"by/object:Ke\" + \"pt {}\").#{S}"
n "l_marshal", "def go = Marshal.load(\"\\x04\\bo:\\tKe\" + \"pt\\x00\").#{S}"
n "l_superclass", "def go = [Taker.new].map(&:class).map(&:superclass).first.new.#{S}", { "app/models/taker.rb" => "class Taker < Kept\nend\n" }
n "l_descendants_map", "def go\n  plain\n  [Upper].flat_map(&:subclasses).first.new.#{S}\nend", { "app/models/upper.rb" => "class Upper\nend\n" }, kept: KEPT.sub("Kept", "Kept < Upper")
n "l_upper_new", "def go\n  plain\n  Upper.subclasses.first.new.#{S}\nend", { "app/models/upper.rb" => "class Upper\nend\n" }, kept: KEPT.sub("Kept", "Kept < Upper")
n "l_receiver_send", "def go\n  Kept.new.missing\nrescue NoMethodError => e\n  e.public_send(:receiver).#{S}\nend"
n "l_binding", "def go\n  k = Kept.new\n  k.me\n  binding.local_variable_get(:k).#{S}\nend"
n "l_tap_const", "def go = self.class.const_get(\"kept\".classify).new.#{S}"
