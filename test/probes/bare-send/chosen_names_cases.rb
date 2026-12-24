# frozen_string_literal: true

# A send whose name is chosen among names the text writes, where one of them changes what the class
# answers. `lit` in the name writes the name alone, as before. In the form of bin/probe.
item = ->(use, more = "") { "class Item\n  attr_accessor :held\n  def initialize = @held = \"a\"\n  def total = \"a\"\n  def mark(given) = given.to_s\n  def self.kept = new.mark(\"a\")\n  def read = @held\n#{more}end\nmodule Late\n  def total = 1\nend\nclass Use\n  def cut(x, first, a = nil, b = nil, &c) = #{use}\nend\n" }
chosen = ->(name) { "x.send(first ? :#{name} : :gsub, a, b, &c)" }
one = ->(name) { "x.send(first ? :#{name} : :gsub, a)" }
rows = {
  "right" => ["x.send(first ? :sub : :gsub, a, b)", "Item.new.total", "Item#total"],
  "remove_method" => [one.(:remove_method), "(Item.superclass.define_method(:total) { 1 }; Use.new.cut(Item, true, :total); Item.new.total)", "Item#total"],
  "undef_method" => [one.(:undef_method), "Item.new.total", "Item#total"],
  "prepend" => [one.(:prepend), "(Use.new.cut(Item, true, Late); Item.new.total)", "Item#total"],
  "extend" => [one.(:extend), "(item = Item.new; Use.new.cut(item, true, Late); item.total)", "Item#total"],
  "extend, alone" => ["x.extend(a)", "(item = Item.new; Use.new.cut(item, true, Late); item.total)", "Item#total"],
  "extend, by its name" => ["x.send(:extend, a)", "(item = Item.new; Use.new.cut(item, true, Late); item.total)", "Item#total"],
  "alias_method" => [chosen.(:alias_method), "(Use.new.cut(Item, true, :total, :object_id); Item.new.total)", "Item#total"],
  "instance_variable_set" => [chosen.(:instance_variable_set), "(item = Item.new; Use.new.cut(item, true, :@held, 1); item.read)", "Item#read"],
  "held=" => ["x.send(first ? :held= : :gsub, a)", "(item = Item.new; Use.new.cut(item, true, 1); item.read)", "Item#read"],
  "class_eval" => [one.(:class_eval), "(Use.new.cut(Item, true, 'def total = 1'); Item.new.total)", "Item#total"],
  "instance_eval" => [one.(:instance_eval), "(item = Item.new; Use.new.cut(item, true, '@held = 1'); item.read)", "Item#read"],
  "class_exec" => ["x.send(first ? :class_exec : :gsub, &c)", "(Use.new.cut(Item, true) { define_method(:total) { 1 } }; Item.new.total)", "Item#total"],
  "define_singleton_method" => ["x.send(first ? :define_singleton_method : :gsub, a, &c)", "(item = Item.new; Use.new.cut(item, true, :total) { 1 }; item.total)", "Item#total"],
  "public_send" => [chosen.(:public_send), "(item = Item.new; Use.new.cut(item, true, :held=, 1); item.read)", "Item#read"],
  "method" => ["x.send(first ? :method : :gsub, a).call(b)", "(item = Item.new; Use.new.cut(item, true, :held=, 1); item.read)", "Item#read"],
  "inject" => [chosen.(:inject), "(Use.new.cut([Item], true, Item, :kept); 1)", "Item#total"],
  "attr_writer" => [one.(:attr_writer), "(Use.new.cut(Item, true, :total); Item.new.total)", "Item#total"],
  "attr_reader" => [one.(:attr_reader), "(Use.new.cut(Item, true, :total); Item.new.total)", "Item#total"],
  "instance_variable_get" => ["x.send(first ? :instance_variable_get : :gsub, a).replace(\"b\")", "Item.new.total", "Item#total"],
  "remove_instance_variable" => [one.(:remove_instance_variable), "(item = Item.new; Use.new.cut(item, true, :@held); item.read)", "Item#read"],
  "const_set" => [chosen.(:const_set), "(Use.new.cut(Object, true, :Late, 1); Item.new.total)", "Item#total"],
  "eval in this frame" => ["(held = \"a\"; send(first ? :eval : :gsub, a); held)", "Use.new.cut(nil, true, \"held = 1\")", "Use#cut"],
  "binding of this frame" => ["(held = \"a\"; send(first ? :binding : :gsub).local_variable_set(:held, 1); held)", "Use.new.cut(nil, true)", "Use#cut"],
  "a name in quotes" => ["x.send(first ? \"attr_reader\" : \"gsub\", a)", "(Use.new.cut(Item, true, :total); Item.new.total)", "Item#total"],
  "a name in a case" => ["x.send((case first when true then :attr_reader else :gsub end), a)", "(Use.new.cut(Item, true, :total); Item.new.total)", "Item#total"],
  "a name after a statement" => ["x.send((first ? (first; :attr_reader) : :gsub), a)", "(Use.new.cut(Item, true, :total); Item.new.total)", "Item#total"],
  "a name of two choices" => ["x.send(first ? :gsub : (a ? :attr_reader : :sub), a)", "(Use.new.cut(Item, false, :total); Item.new.total)", "Item#total"],
  "mark" => ["x.send(first ? :mark : :gsub, a)", "Use.new.cut(Item.new, true, 1).to_i", "Item#mark"]
}
CASES = rows.map { |name, (use, run, target)| [name, item.(use), run, target] }.freeze
