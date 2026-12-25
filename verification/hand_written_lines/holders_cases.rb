# frozen_string_literal: true

# A signature line for one method of a module (Stamped#code) leaves the other
# methods of the module with the holders that the texts show. Each form gives
# the module to one more object, Page, whose `title` is another than the one
# of Order, in a way that a list of holders could miss. LINE=0 leaves the line out.
#   bundle exec bin/probe --ref BRANCH --base main holders_cases.rb
line = ENV["LINE"] == "0" ? "class Nothing\nend\n" : "module Stamped\n  def code: () -> ::String\nend\n"
base = "module Stamped\n  def code = 'a'\n  def shown = title\nend\nclass Order\n  include Stamped\n  def title = 1\nend\nclass Page\n  def title = nil\nend\n"
page = "Page.new.shown"
forms = {
  "control" => ["", "Order.new.shown"],
  "two" => ["class Page\n  include Stamped\nend", page],
  "prepend" => ["class Page\n  prepend Stamped\nend", page],
  "send" => ["Page.send(:include, Stamped)", page],
  "include_call" => ["Page.include(Stamped)", page],
  "eval_text" => ["Page.class_eval('include Stamped')", page],
  "eval_block" => ["Page.class_eval { include Stamped }", page],
  "list" => ["class Page\n  include(*[Stamped])\nend", page],
  "by_name" => ["class Page\n  include Object.const_get(:Stamped)\nend", page],
  "alias" => ["Again = Stamped\nclass Page\n  include Again\nend", page],
  "alias_in" => ["class Page\n  MIXED = [Stamped].freeze\n  MIXED.each { include _1 }\nend", page],
  "through" => ["module Outer\n  include Stamped\nend\nclass Page\n  include Outer\nend", page],
  "through_hook" => ["module Outer\n  def self.included(base) = base.include(Stamped)\nend\nclass Page\n  include Outer\nend", page],
  "through_new" => ["class Page\n  include(Module.new { include Stamped })\nend", page],
  "inherited" => ["class Bare\n  def self.inherited(one)\n    super\n    one.include(Stamped)\n  end\nend\nclass Lid < Bare\n  def title = nil\nend", "Lid.new.shown"],
  "later" => ["class Turn\n  def go = Page.include(Stamped)\nend", "(Turn.new.go; Page.new.shown)"],
  "later_any" => ["class Turn\n  def go(on) = on.include(Stamped)\nend", "(Turn.new.go(Page); Page.new.shown)"],
  "later_both" => ["class Turn\n  def go(on, what) = on.include(what)\nend", "(Turn.new.go(Page, Stamped); Page.new.shown)"],
  "extend" => ["class Turn\n  def go(one) = one.extend(Stamped)\nend", "Turn.new.go(Page.new).shown"],
  "extend_any" => ["class Turn\n  def go(one, what) = one.extend(what)\nend", "Turn.new.go(Page.new, Stamped).shown"],
  "extend_class" => ["class Page\n  extend Stamped\n  def self.title = nil\nend", "Page.shown"],
  "extend_self" => ["module Stamped\n  extend self\n  def self.title = nil\nend", "Stamped.shown"],
  "singleton_open" => ["class Turn\n  def go(one)\n    class << one\n      include Stamped\n    end\n    one\n  end\nend", "Turn.new.go(Page.new).shown"],
  "class_new" => ["class Turn\n  def go = Class.new(Page) { include Stamped }.new\nend", "Turn.new.go.shown"],
  "class_const" => ["Late = Class.new(Page) { include Stamped }", "Late.new.shown"],
  "struct" => ["Row = Struct.new(:title) { include Stamped }", "Row.new(nil).shown"],
  "data" => ["Row = Data.define(:title) do\n  include Stamped\nend", "Row.new(nil).shown"],
  "struct_class" => ["class Row < Struct.new(:title)\n  include Stamped\nend", "Row.new(nil).shown"],
  "bind" => ["class Turn\n  def go(one) = Stamped.instance_method(:shown).bind_call(one)\nend", "Turn.new.go(Page.new)"],
  "define_from" => ["Page.define_method(:shown, Stamped.instance_method(:shown))", page],
  "import" => ["module Fine\n  refine(Page) { import_methods Stamped }\nend\nusing Fine\nclass Turn\n  def go = Page.new.shown\nend", "Turn.new.go"],
  "copy" => ["Copy = Stamped.dup\nclass Page\n  include Copy\nend", page],
  "append" => ["Stamped.send(:append_features, Page)", page],
  "below" => ["class Lid < Order\n  def title = nil\nend", "Lid.new.shown"],
  "below_new" => ["Lid = Class.new(Order) { def title = nil }", "Lid.new.shown"],
  "below_value" => ["PARENT = Order\nclass Lid < PARENT\n  def title = nil\nend", "Lid.new.shown"],
  "beside" => ["module Quiet\n  def title = nil\nend\nclass Order\n  prepend Quiet\nend", "Order.new.shown"],
  "singleton_title" => ["class Turn\n  def go(one)\n    def one.title = nil\n    one\n  end\nend", "Turn.new.go(Order.new).shown"],
  "monitor" => ["class String\n  include Stamped\n  def title = nil\nend", "'a'.shown"],
  "main" => ["include Stamped\ndef title = nil", "Object.new.shown"],
  "gem_class" => ["require 'set'\nclass Set\n  include Stamped\n  def title = nil\nend", "Set.new.shown"]
}
CASES = forms.map { |name, (more, value)| [name, { "probe.rb" => base + more + "\n", "sig/stamps.rbs" => line }, value, "Stamped#shown"] }
