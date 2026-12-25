# frozen_string_literal: true

# A signature line for one method of a module (Stamped#code gives a String,
# which is true of the def) and a call of it on self. Each form has an object
# on which another body answers, or a def of the module that is replaced.
# The target is the method that calls it, and Ruby judges the type written.
#   bundle exec bin/probe --ref BRANCH --base main cases.rb
line = "module Stamped\n  def code: () -> ::String\nend\n"
base = "module Stamped\n  def code = 'a'\n  def shown = code\nend\nclass Order\n  include Stamped\nend\nclass Page\nend\n"
# Two ways by which the module may stand on any class, which the texts then ask of every def.
base += { "loose" => "class Loose\n  include(*[Stamped])\nend\n", "any" => "class Loose < [Page].first\n  include Stamped\nend\n" }.fetch(ENV["SPREAD"], "")
hand = "Hand.give(Page.new).shown"
forms = {
  "control" => ["", "Order.new.shown"],
  "control_given" => ["class Hand\n  def self.give(one) = one.extend(Stamped)\nend", hand],
  # The def that the line speaks of is replaced.
  "class_eval" => ["Stamped.class_eval { def code = nil }", "Order.new.shown"],
  "define_method" => ["Stamped.define_method(:code) { nil }", "Order.new.shown"],
  "reopened" => ["module Stamped\n  def code = nil\nend", "Order.new.shown"],
  "late_eval" => ["class Turn\n  def go = Stamped.class_eval { def code = nil }\nend", "(Turn.new.go; Order.new.shown)"],
  "late_define" => ["class Turn\n  def go = Stamped.define_method(:code) { nil }\nend", "(Turn.new.go; Order.new.shown)"],
  "def_in_def" => ["module Stamped\n  def quiet\n    def code = nil\n  end\nend", "Order.new.tap(&:quiet).shown"],
  # The line stays true, and another body answers.
  "module_new_in" => ["module Stamped\n  Quiet = Module.new { def code = nil }\nend\nOrder.prepend(Stamped::Quiet)", "Order.new.shown"],
  "module_new_given" => ["module Stamped\n  Quiet = Module.new { def code = nil }\nend\nclass Turn\n  def go(one) = one.extend(Stamped::Quiet)\nend", "Turn.new.go(Order.new).shown"],
  "module_new_page" => ["module Stamped\n  Quiet = Module.new { def code = nil }\nend\nPage.include(Stamped::Quiet)\nclass Lid < Page\n  prepend Stamped\n  prepend Stamped::Quiet\nend", "Lid.new.shown"],
  "module_new_local" => ["module Stamped\n  quiet = Module.new { def code = nil }\n  Order.prepend(quiet)\nend", "Order.new.shown"],
  "module_new_any" => ["module Stamped\n  def self.quiet(on) = on.prepend(Module.new { def code = nil })\nend\nStamped.quiet(Order)", "Order.new.shown"],
  "module_new_body" => ["module Stamped\n  Order.prepend(Module.new { def code = nil })\nend", "Order.new.shown"],
  "class_new_in" => ["module Stamped\n  Quiet = Class.new(Order) { def code = nil }\nend", "Stamped::Quiet.new.shown"],
  "macro_block" => ["module Stamped\n  def self.on_order(&body) = Order.class_eval(&body)\n  on_order do\n    def code = nil\n  end\nend", "Order.new.shown"],
  "macro_page" => ["class Module\n  def on_page(&body) = Page.class_eval(&body)\nend\nmodule Stamped\n  on_page do\n    def code = nil\n  end\nend", "(class Page; prepend Module.new; end; Hand.give(Page.new); Class.new(Page) { include Stamped; def code = super() && nil }.new.shown)"],
  "macro_new" => ["module Stamped\n  def self.build(&body) = const_set(:Quiet, Module.new(&body))\n  build do\n    def code = nil\n  end\nend\nOrder.prepend(Stamped::Quiet)", "Order.new.shown"],
  "macro_define" => ["module Stamped\n  def self.on_order(&body) = Order.class_eval(&body)\n  on_order { define_method(:code) { nil } }\nend", "Order.new.shown"],
  "macro_attr" => ["module Stamped\n  def self.on_order(&body) = Order.class_eval(&body)\n  on_order { attr_accessor :code }\nend", "Order.new.shown"],
  "class_eval_there" => ["module Stamped\n  Order.class_eval { def code = nil }\nend", "Order.new.shown"],
  "own_singleton" => ["class Turn\n  def go(one) = one.define_singleton_method(:code) { nil }\nend", "Order.new.tap { Turn.new.go(_1) }.shown"],
  "self_singleton" => ["module Stamped\n  def quiet = define_singleton_method(:code) { nil }\nend", "Order.new.tap(&:quiet).shown"],
  "self_class_attr" => ["module Stamped\n  def quiet = singleton_class.attr_reader(:code)\nend", "Order.new.tap(&:quiet).shown"],
  "self_class_send" => ["module Stamped\n  def quiet = singleton_class.send(:define_method, :code) { nil }\nend", "Order.new.tap(&:quiet).shown"],
  "self_extend" => ["module Stamped\n  module Quiet\n    def code = nil\n  end\n  def quiet = extend(Quiet)\nend", "Order.new.quiet.shown"],
  "class_def" => ["class Order\n  def code = nil\nend", "Order.new.shown"],
  "below_def" => ["class Lid < Order\n  def code = nil\nend", "Lid.new.shown"],
  "given_def" => ["class Page\n  def self.make = new.tap { Hand.give(_1) }\nend\nclass Lid\n  prepend(Module.new { def code = nil })\nend\nclass Lid\n  include Stamped\nend", "Lid.new.shown"],
  "given_struct" => ["Row = Struct.new(:code) { prepend Module.new }\nclass Late < Row\n  include Stamped\n  def code = self[:code]\nend", "Late.new(nil).shown"],
  "struct_holds" => ["Row = Struct.new(:code) { include Stamped }", "Row.new(nil).shown"],
  "struct_unnamed" => ["class Turn\n  def go(names, row) = Struct.new(*names) { include Stamped }.new(*row)\nend", "Turn.new.go([:code], [nil]).shown"],
  "ostruct_in" => ["require 'ostruct'\nclass Turn\n  def go = OpenStruct.new(code: nil).extend(Stamped)\nend\nclass Late < OpenStruct\n  include Stamped\nend", "Late.new(code: nil).shown"],
  "method_missing" => ["class Lid < BasicObject\n  include ::Stamped\n  undef_method :code\n  def method_missing(*) = nil\nend", "::Lid.new.shown"],
  "undef_there" => ["class Bare\n  def code = nil\nend\nclass Lid < Bare\n  include Stamped\nend\nclass Turn\n  def go = Stamped.remove_method(:code)\nend", "(Turn.new.go; Lid.new.shown)"],
  "remove_there" => ["class Bare\n  def code = nil\nend\nclass Lid < Bare\n  include Stamped\nend\nmodule Stamped\n  def self.quiet = remove_method(:code)\nend", "(Stamped.quiet; Lid.new.shown)"],
  "refine_import" => ["module Silent\n  def code = nil\nend\nmodule Quiet\n  refine(Stamped) { import_methods Silent }\nend\nmodule Stamped\n  using Quiet\n  def told = code\nend", "Order.new.shown"],
  "same_last_name" => ["module Admin\n  module Stamped\n    def code = nil\n  end\nend\nclass Order\n  prepend Admin::Stamped\nend", "Order.new.shown"],
  "same_last_eval" => ["module Admin\n  module Stamped\n  end\n  Stamped.class_eval { def code = nil }\nend\nclass Order\n  prepend Admin::Stamped\nend", "Order.new.shown"],
  "top_def" => ["class Lid\n  def code = nil\nend\ndef Lid.make = new.extend(Stamped).tap { |one| one.singleton_class.prepend(QUIET) }\nQUIET = Module.new { def code = nil }", "Lid.make.shown"]
}
CASES = forms.flat_map { |name, (more, value)| [[name, { "probe.rb" => base + more + "\n", "sig/stamps.rbs" => line }, value, "Stamped#shown"]] }
