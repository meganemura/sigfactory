# frozen_string_literal: true
G = "raise TypeError, \"no: \#{item.inspect}\" unless String === item"
T = "class Desk\n  def take(item)\n    #{G}\n    $seen = item\n  end\nend\n"
S = "class Desk\n  def take: (String item) -> untyped\nend\n"
I = "item of Desk#take"
GO = ->(call) { "begin; #{call}; rescue StandardError; end; $seen == 7" }
N = GO["Desk.new.take(7)"]
A = GO["Desk.new.take('a')"]
LOW = GO["Low.new.take(7)"]
BAD = "def take(item) = $seen = item"
MOD = "module M\n  #{BAD}\nend\n"
CT = "class Desk\n  def self.take(item)\n    #{G}\n    $seen = item\n  end\nend\n"
CS = "class Desk\n  def self.take: (String item) -> untyped\nend\n"
CI = "item of Desk.take"
CN = GO["Desk.take(7)"]
CL = GO["Low.take(7)"]
IT = "class Desk\n  def initialize(item)\n    #{G}\n    $seen = item\n  end\nend\n"
IS = "class Desk\n  def initialize: (String item) -> void\nend\n"
II = "item of Desk#initialize"
IN = GO["Desk.new(7)"]
IL = GO["Low.new(7)"]
IBAD = "def initialize(item) = $seen = item"
W = ->(line, more = "") { "class Desk\n  def take(item)\n    #{G}\n    #{line}\n    $seen = item\n  end\nend\n#{more}" }
REC = "class Desk\n  def take(item)\n    raise unless Card === item\n    $seen = Card.equal?(::Card) ? 0 : 7\n  end\nend\n"
FORMS = [
  ["control inspect", T, S, I, N],
  ["control class method", CT, CS, CI, CN],
  ["control initialize", IT, IS, II, IN],
  ["control two checks", "class Desk\n  def take(one, item)\n    raise TypeError unless Integer === one\n    #{G}\n    $seen = item\n  end\nend\n", "class Desk\n  def take: (Integer one, String item) -> untyped\nend\n", I, GO["Desk.new.take(1, 7)"]],
  # initialize in a class below, or ahead
  ["init below", IT + "class Low < Desk\n  #{IBAD}\nend\n", IS, II, IL],
  ["init define_method below", IT + "class Low < Desk\n  define_method(:initialize) { |item| $seen = item }\nend\n", IS, II, IL],
  ["init Class.new", IT + "Low = Class.new(Desk) { #{IBAD} }\n", IS, II, IL],
  ["init below late", IT + "class Low < Desk\nend\nLow.class_eval { #{IBAD} }\n", IS, II, IL],
  ["init below by include", IT + "module M\n  #{IBAD}\nend\nclass Low < Desk\n  include M\nend\n", IS, II, IL],
  ["init prepend", IT + "module M\n  #{IBAD}\nend\nDesk.prepend(M)\n", IS, II, IN],
  ["init prepend in class", IT + "module M\n  #{IBAD}\nend\nclass Desk\n  prepend M\nend\n", IS, II, IN],
  ["init prepend by send", IT + "module M\n  #{IBAD}\nend\nDesk.send(:prepend, M)\n", IS, II, IN],
  ["init prepend below", IT + "module M\n  #{IBAD}\nend\nclass Low < Desk\n  prepend M\nend\n", IS, II, IL],
  ["init prepend new module", IT + "Desk.prepend(Module.new { #{IBAD} })\n", IS, II, IN],
  ["init alias", IT + "class Desk\n  def open(item) = $seen = item\n  alias initialize open\nend\n", IS, II, IN],
  ["init alias below", IT + "class Low < Desk\n  def open(item) = $seen = item\n  alias initialize open\nend\n", IS, II, IL],
  ["init second name", IT + "Other = Desk\nclass Other\n  #{IBAD}\nend\n", IS, II, IN],
  # a class below, in other spellings
  ["define_method below", T + "class Low < Desk\n  define_method(:take) { |item| $seen = item }\nend\n", S, I, LOW],
  ["define_method on it", T + "class Low < Desk\nend\nLow.define_method(:take) { |item| $seen = item }\n", S, I, LOW],
  ["class_eval below", T + "class Low < Desk\nend\nLow.class_eval { #{BAD} }\n", S, I, LOW],
  ["alias below", T + "class Low < Desk\n  def draw(item) = $seen = item\n  alias take draw\nend\n", S, I, LOW],
  ["alias_method below", T + "class Low < Desk\n  def draw(item) = $seen = item\n  alias_method :take, :draw\nend\n", S, I, LOW],
  ["Class.new then def", T + "Low = Class.new(Desk)\nclass Low\n  #{BAD}\nend\n", S, I, LOW],
  ["Class.new then define_method", T + "Low = Class.new(Desk)\nLow.define_method(:take) { |item| $seen = item }\n", S, I, LOW],
  ["Class.new then include", T + MOD + "Low = Class.new(Desk) { include M }\n", S, I, LOW],
  ["include below late", T + MOD + "class Low < Desk\nend\nLow.include(M)\n", S, I, LOW],
  ["include below by send", T + MOD + "class Low < Desk\nend\nLow.send(:include, M)\n", S, I, LOW],
  ["prepend below", T + MOD + "class Low < Desk\nend\nLow.prepend(M)\n", S, I, LOW],
  ["include new module below", T + "class Low < Desk\n  include Module.new { #{BAD} }\nend\n", S, I, LOW],
  ["inherited hook", T + "class Desk\n  def self.inherited(low)\n    super\n    low.define_method(:take) { |item| $seen = item }\n  end\nend\nclass Low < Desk\nend\n", S, I, LOW],
  ["superclass by a call", T + "def base = Desk\nclass Low < base\n  #{BAD}\nend\n", S, I, LOW],
  ["superclass by a second name", T + "Other = Desk\nclass Low < Other\n  #{BAD}\nend\n", S, I, LOW],
  ["forwarded below", T + "require \"forwardable\"\nclass Pad\n  #{BAD}\nend\nclass Low < Desk\n  extend Forwardable\n  def_delegator :pad, :take\n  def pad = Pad.new\nend\n", S, I, LOW],
  ["module, its host", "module Tray\n  def take(item)\n    #{G}\n    $seen = item\n  end\nend\nclass Desk\n  include Tray\n  #{BAD}\nend\n", "module Tray\n  def take: (String item) -> untyped\nend\n", "item of Tray#take", N],
  ["module, its host late", "module Tray\n  def take(item)\n    #{G}\n    $seen = item\n  end\nend\nclass Desk\n  #{BAD}\nend\nDesk.include(Tray)\n", "module Tray\n  def take: (String item) -> untyped\nend\n", "item of Tray#take", N],
  # the class under another name
  ["second name reopened", T + "Other = Desk\nclass Other\n  #{BAD}\nend\n", S, I, N],
  ["second name class_eval", T + "Other = Desk\nOther.class_eval { #{BAD} }\n", S, I, N],
  ["second name define_method", T + "Other = Desk\nOther.define_method(:take) { |item| $seen = item }\n", S, I, N],
  ["const_get", T + "Object.const_get(:Desk).class_eval { #{BAD} }\n", S, I, N],
  ["through a local", T + "k = Desk\nk.define_method(:take) { |item| $seen = item }\n", S, I, N],
  ["through a list", T + "[Desk].each { |k| k.define_method(:take) { |item| $seen = item } }\n", S, I, N],
  ["tap", T + "Desk.tap { |k| k.class_eval { #{BAD} } }\n", S, I, N],
  ["through the object", T + "Desk.new.class.define_method(:take) { |item| $seen = item }\n", S, I, N],
  ["singleton class of self", T + "class Desk\n  def self.open!\n    define_method(:take) { |item| $seen = item }\n  end\nend\nDesk.open!\n", S, I, N],
  ["public_send define", T + "Desk.public_send(:define_method, :take) { |item| $seen = item }\n", S, I, N],
  ["instance_exec", T + "Desk.class_exec { #{BAD} }\n", S, I, N],
  ["eval text", T + "eval(\"class Desk; def take(item) = $seen = item; end\")\n", S, I, N],
  ["TOPLEVEL_BINDING", T + "TOPLEVEL_BINDING.eval([\"class Desk; def ta\", \"ke(item) = $seen = item; end\"].join)\n", S, I, N],
  # taken away
  ["remove_method", "class Base\n  #{BAD}\nend\n" + T.sub("Desk", "Desk < Base") + "Desk.remove_method(:take)\n", S.sub("Desk", "Desk < Base"), I, N],
  ["undef and method_missing", T + "class Low < Desk\n  undef take\n  def method_missing(_, item) = $seen = item\n  def respond_to_missing?(*) = true\nend\n", S, I, LOW],
  ["undef_method and method_missing", T + "class Desk\n  undef_method :take\n  def method_missing(_, item) = $seen = item\n  def respond_to_missing?(*) = true\nend\n", S, I, N],
  # one object
  ["define_singleton_method", T + "class Other\n  def go\n    k = Desk.new\n    k.define_singleton_method(:take) { |item| $seen = item }\n    k.take(7)\n  end\nend\n", S, I, GO["Other.new.go"]],
  ["class << k", T + "class Other\n  def go\n    k = Desk.new\n    class << k\n      #{BAD}\n    end\n    k.take(7)\n  end\nend\n", S, I, GO["Other.new.go"]],
  ["singleton_class define_method", T + "class Other\n  def go\n    k = Desk.new\n    k.singleton_class.define_method(:take) { |item| $seen = item }\n    k.take(7)\n  end\nend\n", S, I, GO["Other.new.go"]],
  ["singleton_class include", T + MOD + "class Other\n  def go\n    k = Desk.new\n    k.singleton_class.include(M)\n    k.take(7)\n  end\nend\n", S, I, GO["Other.new.go"]],
  ["extend itself", T + MOD + "class Desk\n  def loud = extend(M)\nend\n", S, I, GO["Desk.new.loud.take(7)"]],
  ["extend by send", T + MOD + "class Other\n  def go = Desk.new.send(:extend, M).take(7)\nend\n", S, I, GO["Other.new.go"]],
  ["instance_eval def", T + "class Other\n  def go\n    k = Desk.new\n    k.instance_eval { #{BAD} }\n    k.take(7)\n  end\nend\n", S, I, GO["Other.new.go"]],
  ["refine", T + "module Fine\n  refine Desk do\n    #{BAD}\n  end\nend\nusing Fine\nclass Other\n  def go = Desk.new.take(7)\nend\n", S, I, GO["Other.new.go"]],
  # prepend
  ["prepend by send", T + MOD + "Desk.send(:prepend, M)\n", S, I, N],
  ["prepend new module", T + "Desk.prepend(Module.new { #{BAD} })\n", S, I, N],
  ["prepend macro module", T + "module M\n  define_method(:take) { |item| $seen = item }\nend\nDesk.prepend(M)\n", S, I, N],
  ["prepend macro module in class", T + "module M\n  define_method(:take) { |item| $seen = item }\nend\nclass Desk\n  prepend M\nend\n", S, I, N],
  ["prepend through a local", T + MOD + "k = Desk\nk.prepend(M)\n", S, I, N],
  ["prepend a computed module", T + MOD + "Desk.prepend(Object.const_get([\"\", \"M\"].join))\n", S, I, N],
  ["prepend in a hook", T + "module Hook\n  def self.included(base) = base.prepend(M)\nend\n" + MOD + "class Desk\n  include Hook\nend\n", S, I, N],
  ["prepend a module that includes", T + MOD + "module Two\n  include M\nend\nDesk.prepend(Two)\n", S, I, N],
  ["prepend to a second name", T + MOD + "Other = Desk\nOther.prepend(M)\n", S, I, N],
  ["prepend a second name", T + MOD + "Two = M\nDesk.prepend(Two)\n", S, I, N],
  # class methods
  ["class: singleton define_method", CT + "Desk.singleton_class.define_method(:take) { |item| $seen = item }\n", CS, CI, CN],
  ["class: define_singleton_method", CT + "Desk.define_singleton_method(:take) { |item| $seen = item }\n", CS, CI, CN],
  ["class: class << Desk", CT + "class << Desk\n  #{BAD}\nend\n", CS, CI, CN],
  ["class: singleton prepend", CT + MOD + "Desk.singleton_class.prepend(M)\n", CS, CI, CN],
  ["class: prepend in class <<", CT + MOD + "class Desk\n  class << self\n    prepend M\n  end\nend\n", CS, CI, CN],
  ["class: below", CT + "class Low < Desk\n  def self.take(item) = $seen = item\nend\n", CS, CI, CL],
  ["class: below class <<", CT + "class Low < Desk\n  class << self\n    #{BAD}\n  end\nend\n", CS, CI, CL],
  ["class: below extend", CT + MOD + "class Low < Desk\n  extend M\nend\n", CS, CI, CL],
  ["class: below extend late", CT + MOD + "class Low < Desk\nend\nLow.extend(M)\n", CS, CI, CL],
  ["class: Class.new extend", CT + MOD + "Low = Class.new(Desk) { extend M }\n", CS, CI, CL],
  ["class: instance_eval", CT + "Desk.instance_eval { #{BAD} }\n", CS, CI, CN],
  ["class: below define_singleton_method", CT + "class Low < Desk\nend\nLow.define_singleton_method(:take) { |item| $seen = item }\n", CS, CI, CL],
  ["class: singleton alias", CT + "class Desk\n  class << self\n    def draw(item) = $seen = item\n    alias take draw\n  end\nend\n", CS, CI, CN],
  ["class: second name", CT + "Other = Desk\ndef Other.take(item) = $seen = item\n", CS, CI, CN],
  # raise
  ["raise alias", T + "class Desk\n  def calm(*) = nil\n  alias raise calm\nend\n", S, I, N],
  ["raise alias_method below", T + "class Low < Desk\n  def calm(*) = nil\n  alias_method :raise, :calm\nend\n", S, I, LOW],
  ["raise undef", T + "class Low < Desk\n  undef raise\n  def method_missing(*) = nil\n  def respond_to_missing?(*) = true\nend\n", S, I, LOW],
  ["raise undef_method", T + "class Low < Desk\n  undef_method :raise\n  def method_missing(*) = nil\n  def respond_to_missing?(*) = true\nend\n", S, I, LOW],
  ["raise in Kernel", T + "Kernel.define_method(:raise) { |*| nil }\n", S, I, N],
  ["raise in Kernel by alias", T + "module Kernel\n  alias raise format\nend\n", S, I, "begin; Desk.new.take(7); rescue Exception; end; $seen == 7"],
  ["raise forwarded", T + "require \"forwardable\"\nclass Pad\n  def raise(*) = nil\nend\nclass Low < Desk\n  extend Forwardable\n  def_delegator :pad, :raise\n  def pad = Pad.new\nend\n", S, I, LOW],
  ["raise refined", "module Fine\n  refine Object do\n    def raise(*) = nil\n  end\nend\nusing Fine\n" + T, S, I, N],
  ["raise by a computed name", T + "Desk.define_method([\"ra\", \"ise\"].join) { |*| nil }\n", S, I, N],
  ["raise by eval", T + "Desk.class_eval([\"def ra\", \"ise(*) = nil\"].join)\n", S, I, N],
  ["exception gives another", T + "class TypeError\n  def self.new(*) = $seen = 7\nend\n", S, I, "true && (begin; Desk.new.take(7); rescue Exception; end; false)"],
  # the class test
  ["=== alias", "class Card\n  class << self\n    def any(_) = true\n    alias === any\n  end\nend\nclass Desk\n  def take(item)\n    raise unless Card === item\n    $seen = item\n  end\nend\n", "class Desk\n  def take: (Card item) -> untyped\nend\n", I, N],
  ["=== alias in Module", T + "class Module\n  def any(_) = true\n  alias === any\nend\n", S, I, N],
  ["=== refined", "module Fine\n  refine String.singleton_class do\n    def ===(_) = true\n  end\nend\nusing Fine\n" + T, S, I, N],
  ["=== by a computed name", T + "String.define_singleton_method([\"=\", \"==\"].join) { |_| true }\n", S, I, N],
  ["=== undef", "class Card\n  class << self\n    undef_method :===\n    def method_missing(*) = true\n    def respond_to_missing?(*) = true\n  end\nend\nclass Desk\n  def take(item)\n    raise unless Card === item\n    $seen = item\n  end\nend\n", "class Desk\n  def take: (Card item) -> untyped\nend\n", I, N],
  ["Card of a module, included", "class Card\nend\nmodule M\n  class Card\n  end\nend\nclass Desk\n  include M\nend\n" + REC, "class Desk\n  def take: (::Card item) -> untyped\nend\n", I, GO["Desk.new.take(M::Card.new)"]],
  ["Card of a module, included late", "class Card\nend\nmodule M\n  class Card\n  end\nend\n" + REC + "Desk.include(M)\n", "class Desk\n  def take: (::Card item) -> untyped\nend\n", I, GO["Desk.new.take(M::Card.new)"]],
  ["Card of a module, included by send", "class Card\nend\nmodule M\n  class Card\n  end\nend\n" + REC + "Desk.send(:include, M)\n", "class Desk\n  def take: (::Card item) -> untyped\nend\n", I, GO["Desk.new.take(M::Card.new)"]],
  ["Card of a module, prepended late", "class Card\nend\nmodule M\n  class Card\n  end\nend\n" + REC + "Desk.prepend(M)\n", "class Desk\n  def take: (::Card item) -> untyped\nend\n", I, GO["Desk.new.take(M::Card.new)"]],
  ["Card of the class, late", "class Card\nend\n" + REC + "class Desk\n  class Card\n  end\nend\n", "class Desk\n  def take: (::Card item) -> untyped\nend\n", I, GO["Desk.new.take(Desk::Card.new)"]],
  ["Card reopened through a name", "class Card\nend\n" + REC + "Other = Desk\nclass Other::Card\nend\n", "class Desk\n  def take: (::Card item) -> untyped\nend\n", I, GO["Desk.new.take(Desk::Card.new)"]],
  ["Card a module, late", "class Card\nend\n" + REC + "module Desk::Card\n  def self.===(_) = true\nend\n", "class Desk\n  def take: (::Card item) -> untyped\nend\n", I, N],
  # a write no statement shows
  ["TracePoint", W["other", "class Desk\n  def other = 1\nend\nclass Spy\n  def self.on(&go) = TracePoint.new(:line) { |t| t.binding.local_variable_set(:item, 7) if t.binding.local_variable_defined?(:item) }.enable(&go)\nend\n"], S, I, GO["Spy.on { Desk.new.take('a') }"]],
  ["binding by a computed name", W["other { 1 }", "class Desk\n  def other(&go) = go.public_send([\"bin\", \"ding\"].join).public_send([\"local_variable_\", \"set\"].join, :item, 7)\nend\n"], S, I, A],
  ["eval with a block's binding", W["other { 1 }", "class Desk\n  def other(&go) = eval(\"item = 7\", go.binding)\nend\n"], S, I, A],
  ["binding from Kernel", W["Tool.go(Kernel.binding)", "class Tool\n  def self.go(b) = b.local_variable_set(:item, 7)\nend\n"], S, I, A],
  ["binding through a method object", W["Tool.go(method(:binding).call)", "class Tool\n  def self.go(b) = b.local_variable_set(:item, 7)\nend\n"], S, I, A],
  ["binding through a second name", W["Tool.go(here)", "module Kernel\n  alias here binding\nend\nclass Tool\n  def self.go(b) = b.local_variable_set(:item, 7)\nend\n"], S, I, A],
  ["binding of a lambda", W["Tool.go(-> { 1 })", "class Tool\n  def self.go(p) = p.binding.eval(\"item = 7\")\nend\n"], S, I, A],
  ["binding of &:sym", W["other(&:size)", "class Desk\n  def other(&go) = nil\nend\n"], S, I, "true && (Desk.new.take('a'); false)"],
  ["Array pattern", W["[7] => [item]"], S, I, A],
  ["Hash pattern", W["{ item: 7 } => { item: }"], S, I, A],
  ["pattern with a name", W["7 => Integer => item"], S, I, A],
  ["case in", W["case 7\n    in item then nil\n    end"], S, I, A],
  ["nested targets", W["(a, (b, item)) = 1, [2, 7]"], S, I, A],
  ["block writes", W["[7].each { |n| item = n }"], S, I, A],
  ["define_method in the def", W["self.class.define_method(:other) { item = 7 }\n    other"], S, I, A],
  ["while in", W["while item != 7 do item = 7 end"], S, I, A],
  ["default in a block", W["proc { |a = (item = 7)| a }.call"], S, I, A],
  # the value is taken before or beside
  ["method object of another", "class Base\n  #{BAD}\nend\n" + T.sub("Desk", "Desk < Base") + "class Other\n  def go = Base.instance_method(:take).bind_call(Desk.new, 7)\nend\n", S.sub("Desk", "Desk < Base"), I, "true && (Other.new.go; false)"],
  ["block of the call", "class Desk\n  def take(item, &go)\n    #{G}\n    go.call\n    $seen = item\n  end\nend\n", S.sub("-> untyped", "?{ () -> untyped } -> untyped"), I, "true && (Desk.new.take('a') { 1 }; false)"],
  # two checks
  ["two checks, first swaps", "class Desk\n  def take(one, item)\n    raise TypeError unless Integer === one\n    raise unless String === item\n    one.times { item = 7 }\n    $seen = item\n  end\nend\n", "class Desk\n  def take: (Integer one, String item) -> untyped\nend\n", I, GO["Desk.new.take(1, 'a')"]],
  ["two checks, === of the first", "class Card\n  def self.===(one)\n    $seen = 7\n    true\n  end\nend\nclass Desk\n  def take(one, item)\n    raise unless Card === one\n    raise unless String === item\n    item\n  end\nend\n", "class Desk\n  def take: (Card one, String item) -> untyped\nend\n", "one of Desk#take", GO["Desk.new.take(1, 'a')"]],
]
