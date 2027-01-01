# frozen_string_literal: true

# A module takes what `title` gives from the one class that the calls and the
# outlines show to hold it. Each form gives it to one more class, whose
# `title` is a String, in a way that neither of them shows.
base = "module Stamped\n  def told = title\nend\nclass Order\n  include Stamped\n  def title = 1\nend\nclass Page\n  def title = 's'\nend\n"
page = "Page.new.told"
forms = {
  "control" => ["", "Order.new.told"],
  "include" => ["class Page\n  include Stamped\nend", page],
  "prepend" => ["class Page\n  prepend Stamped\nend", page],
  "prepend_self" => ["class Page\n  self.prepend(::Stamped)\nend", page],
  "prepend_send" => ["class Page\n  send(:prepend, Stamped)\nend", page],
  "prepend_two" => ["module Other\nend\nclass Page\n  prepend Other, Stamped\nend", page],
  "prepend_nested" => ["module Admin\n  class Leaf\n    prepend Stamped\n    def title = 's'\n  end\nend", "Admin::Leaf.new.told"],
  "prepend_outer" => ["module Outer\n  prepend Stamped\nend\nclass Page\n  include Outer\nend", page],
  "prepend_singleton" => ["class Page\n  def self.title = 's'\n  class << self\n    prepend Stamped\n  end\nend", "Page.told"],
  "include_singleton" => ["class Page\n  def self.title = 's'\n  class << self\n    include Stamped\n  end\nend", "Page.told"],
  "prepend_if" => ["class Page\n  prepend Stamped if true\nend", page],
  "prepend_begin" => ["class Page\n  begin\n    prepend Stamped\n  end\nend", page],
  "prepend_constant" => ["Page.prepend(Stamped)", page],
  "prepend_module" => ["module Outer\n  def title = 's'\n  prepend Stamped\nend\nclass Leaf\n  include Outer\nend", "Leaf.new.told"],
  "eval_text" => ["Page.class_eval('include Stamped')", page],
  "module_eval" => ["Page.module_eval(\"include Stamped\")", page],
  "eval_here" => ["Page.class_eval <<~CODE\n  include Stamped\nCODE", page],
  "eval_self" => ["class Page\n  class_eval 'prepend Stamped'\nend", page],
  "eval_plain" => ["eval('class Page; include Stamped; end')", page],
  "eval_plain_call" => ["eval('Page.include(Stamped)')", page],
  "eval_kernel" => ["Kernel.eval('Page.include(Stamped)')", page],
  "instance_eval" => ["Page.instance_eval('include Stamped')", page],
  "eval_extend" => ["class Turn\n  def go(one) = one.instance_eval('extend Stamped; self')\nend", "Turn.new.go(Page.new).told"],
  "eval_local" => ["code = 'include Stamped'\nPage.class_eval(code)", page],
  "eval_const" => ["CODE = 'include Stamped'\nPage.class_eval(CODE)", page],
  "eval_joined" => ["Page.class_eval('include ' + 'Stamped')", page],
  "eval_adjacent" => ["Page.class_eval('include ' 'Stamped')", page],
  "eval_part" => ["name = 'Stamped'\nPage.class_eval(\"include \#{name}\")", page],
  "eval_part_there" => ["word = 'include'\nPage.class_eval(\"\#{word} Stamped\")", page],
  "eval_send" => ["Page.send(:class_eval, 'include Stamped')", page],
  "eval_computed" => ["Page.class_eval('include Object.const_get(:Stamped)')", page],
  "eval_alias" => ["Page.class_eval('Again = ::Stamped; include Again')", page],
  "eval_list" => ["Page.class_eval('[Stamped].each { |one| include one }')", page],
  "eval_binding" => ["binding.eval('Page.include(Stamped)')", page],
  "eval_percent" => ["Page.class_eval(%q(include Stamped))", page],
  "eval_format" => ["Page.class_eval(format('include %s', 'Stamped'))", page],
  "const_get_mix" => ["Object.const_get(:Page).include(Stamped)", page]
}
CASES = forms.map { |name, (more, value)| [name, { "probe.rb" => base + more + "\n" }, value, "Stamped#told"] }
