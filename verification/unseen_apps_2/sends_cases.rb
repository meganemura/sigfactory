# frozen_string_literal: true

# Plain projects, in the form of bin/probe. ONLY names some forms.
# rest_*: a macro that sends each name of its rest parameter, and another way for a name to come.
# held_*: a send in a macro's methods, and another way for a class to have the macro.
# super_*: a super in what define_method makes. rows_*: a loop over a literal hash that defines names.
# block_*: a block that a call is handed.
SEND = "fields.each { |field| define_method(\"\#{field}_x\") { |**all| send(field, **all) } }"
shelf = "class Shelf\n  def self.priced(*fields)\n    #{SEND}\n  end\nend\n"
mod = "module Priced\n  def self.included(base) = base.extend(ClassMethods)\n  module ClassMethods\n    def priced(*fields)\n      #{SEND}\n    end\n  end\nend\n"
known = "class Box < Shelf\n  priced :size\n  def size(**) = 1\nend\n"
used = "class Tin\n  include Priced\n  priced :size\n  def size(**) = 1\nend\n"
fill = ->(name, more = "", last = "") { "class #{name}\n#{more}  def run = fill(\"a\")\n  def title = @title\n  private def fill(item) = @title = item\n#{last}end\n" }
go = "c = Crate.new; c.run; c.fill_x(k: 1); c.title"
title = ->(more = "") { "class Crate\n  def title = \"a\"\nend\n#{more}" }
FORMS = {
  "rest_right" => [shelf + known + fill.("Crate"), "c = Crate.new; c.run; c.title"],
  "rest_named" => [shelf + known + fill.("Crate < Shelf", "", "  priced :fill\n"), go],
  "rest_super" => [shelf + known + "class Rack < Shelf\n  def self.priced(*fields) = super(:fill)\nend\n" + fill.("Crate < Rack", "", "  priced :size\n"), go],
  "rest_super_all" => [shelf + known + "class Rack < Shelf\n  def self.priced(*fields)\n    fields << :fill\n    super\n  end\nend\n" + fill.("Crate < Rack", "", "  priced :size\n"), go],
  "rest_method" => [shelf + known + fill.("Crate < Shelf", "", "  %i[fill].each(&method(:priced))\n"), go],
  "rest_alias" => [shelf + known + fill.("Crate < Shelf", "", "  class << self\n    alias costed priced\n  end\n  costed :fill\n"), go],
  "rest_alias_method" => [shelf + known + fill.("Crate < Shelf", "", "  singleton_class.alias_method :costed, :priced\n  costed :fill\n"), go],
  "rest_sent" => [shelf + known + fill.("Crate < Shelf", "", "  public_send(:priced, :fill)\n"), go],
  "rest_sent_in_parts" => [shelf + known + fill.("Crate < Shelf", "", "  public_send(\"pri\#{:ced}\", :fill)\n"), go],
  "rest_forwarded" => [shelf + known + "class Rack < Shelf\n  def self.costed(...) = priced(...)\nend\n" + fill.("Crate < Rack", "", "  costed :fill\n"), go],
  "rest_unnamed" => [shelf + known + "class Rack < Shelf\n  def self.costed(*) = priced(*)\nend\n" + fill.("Crate < Rack", "", "  costed :fill\n"), go],
  "rest_symbol_proc" => [shelf + known + fill.("Crate < Shelf", "", "  :priced.to_proc.call(self, :fill)\n"), go],
  "rest_missing" => [shelf + known + "class Rack < Shelf\n  def self.method_missing(name, *all) = priced(*all)\nend\n" + fill.("Crate < Rack", "", "  costed :fill\n"), go],
  "rest_in_front" => ["class Shelf\n  def self.priced(digits = 2, *fields)\n    #{SEND}\n  end\nend\nclass Box < Shelf\n  priced 2, :size\n  def size(**) = 1\nend\n" + fill.("Crate < Shelf", "", "  priced :size, :fill\n  def size(**) = 1\n"), go],
  "rest_with_keys" => ["class Shelf\n  def self.priced(first, *fields, **all)\n    #{SEND.sub("**all)", "**all)")}\n  end\nend\nclass Box < Shelf\n  priced 1, :size\n  def size(**) = 1\nend\n" + fill.("Crate < Shelf", "", "  priced({ a: 1 }, :fill)\n"), go],
  "rest_in_an_object" => ["class Crate\n  def run = fill(\"a\")\n  def title = @title\n  def all(*names) = names.each { |name| send(name, k: 1) }\n  def go = all(:fill)\n  private def fill(item) = @title = item\nend\n", "c = Crate.new; c.run; c.go; c.title"],
  "rest_by_a_yield" => ["class Crate\n  def run = fill(\"a\")\n  def title = @title\n  def all(*names) = names.each { |name| send(name, k: 1) }\n  def names = yield(:fill)\n  def size(**) = 1\n  def go = (all(:size); names(&method(:all)))\n  private def fill(item) = @title = item\nend\n", "c = Crate.new; c.run; c.go; c.title"],
  "held_right" => [mod + used + fill.("Crate"), "c = Crate.new; c.run; c.title"],
  "held_extend" => [mod + used + fill.("Crate") + "Crate.extend(Priced::ClassMethods)\nCrate.priced(\"fi\#{:ll}\")\n", go],
  "held_include" => [mod + used + fill.("Crate") + "Crate.include(Priced)\nCrate.priced(\"fi\#{:ll}\")\n", go],
  "held_singleton" => [mod + used + fill.("Crate") + "Crate.singleton_class.include(Priced::ClassMethods)\nCrate.priced(\"fi\#{:ll}\")\n", go],
  "held_singleton_body" => [mod + used + fill.("Crate", "  class << self\n    include Priced::ClassMethods\n  end\n", "  priced \"fi\#{:ll}\"\n"), go],
  "held_list" => [mod + used + fill.("Crate") + "[Crate].each { |one| one.extend(Priced::ClassMethods) }\nCrate.priced(\"fi\#{:ll}\")\n", go],
  "held_sent" => [mod + used + fill.("Crate") + "Crate.send(:extend, Priced::ClassMethods)\nCrate.priced(\"fi\#{:ll}\")\n", go],
  "held_by_name" => [mod + used + fill.("Crate") + "Object.const_get(\"Crate\").extend(Priced.const_get(\"ClassMethods\"))\nCrate.priced(\"fi\#{:ll}\")\n", go],
  "held_through_a_module" => [mod + used + "module Both\n  def self.included(base) = base.include(Priced)\nend\n" + fill.("Crate", "  include Both\n", "  priced \"fi\#{:ll}\"\n"), go],
  "held_methods_in_a_module" => [mod + used + "module Wide\n  include Priced::ClassMethods\nend\n" + fill.("Crate", "  extend Wide\n", "  priced \"fi\#{:ll}\"\n"), go],
  "held_inherited" => [mod + used + "class Rack\n  include Priced\n  def self.inherited(base) = base.priced(\"fi\#{:ll}\")\nend\n" + fill.("Crate < Rack"), go],
  "held_class_new" => [shelf + known + "Crate = Class.new(Shelf) do\n  def run = fill(\"a\")\n  def title = @title\n  private def fill(item) = @title = item\n  priced \"fi\#{:ll}\"\nend\n", go],
  "held_in_module_class" => ["class Module\n  def priced(*fields)\n    #{SEND}\n  end\nend\n" + fill.("Crate", "", "  priced \"fi\#{:ll}\"\n"), go],
  "held_bound" => [mod + used + fill.("Crate") + "Priced::ClassMethods.instance_method(:priced).bind_call(Crate, \"fi\#{:ll}\")\n", go],
  "held_delegated" => ["class Shelf\n  def self.priced(on, *fields)\n    fields.each { |field| on.define_method(\"\#{field}_x\") { |**all| send(field, **all) } }\n  end\nend\n" + fill.("Crate") + "Shelf.priced(Crate, \"fi\#{:ll}\")\n", go],
  "held_reopened_self" => ["class Shelf\n  def self.priced(*fields)\n    fields.each { |field| class_eval { define_method(\"\#{field}_x\") { |c, **all| c.instance_eval { send(field, **all) } } } }\n  end\nend\n" + fill.("Crate") + "Shelf.priced(\"fi\#{:ll}\")\n", "c = Crate.new; c.run; Shelf.new.fill_x(c, k: 1); c.title"],
  "super_right" => ["class Box\n  define_method(:fill) { |item| item }\nend\n" + fill.("Crate"), "c = Crate.new; c.run; c.title"],
  "super_below" => [fill.("Crate") + "class Box < Crate\n  define_method(:fill) { |item| super({ k: 1 }) }\nend\n", "c = Box.new; c.run; c.title"],
  "super_module" => ["class Box\n  LOUD = Module.new { define_method(:fill) { |item| super({ k: 1 }) } }\nend\n" + fill.("Crate", "  prepend Box::LOUD\n"), "c = Crate.new; c.run; c.title"],
  "super_class_new" => [fill.("Crate") + "class Box\n  LOUD = Class.new(Crate) { define_method(:fill) { |item| super({ k: 1 }) } }\nend\n", "c = Box::LOUD.new; c.run; c.title"],
  "super_eval" => [fill.("Crate") + "class Low < Crate\nend\nclass Box\n  Low.class_eval { define_method(:fill) { |item| super({ k: 1 }) } }\nend\n", "c = Low.new; c.run; c.title"],
  "super_late_module" => ["module Fills\n  def run = fill(\"a\")\n  def title = @title\n  private def fill(item) = @title = item\nend\nclass Box\n  define_method(:fill) { |item| super({ k: 1 }) }\nend\nBox.include(Fills)\n", "c = Box.new; c.run; c.title", "Fills#title"],
  "super_def_in_block" => [fill.("Crate") + "class Low < Crate\nend\nclass Box\n  [Low].each { |low| low.class_eval { def fill(item) = super({ k: 1 }) } }\nend\n", "c = Low.new; c.run; c.title"],
  "super_def_exec" => [fill.("Crate") + "class Low < Crate\nend\nclass Box\n  def self.go(on) = on.class_exec { define_method(:fill) { |item| super({ k: 1 }) } }\nend\nBox.go(Low)\n", "c = Low.new; c.run; c.title"],
  "chosen_right" => [fill.("Crate") + "class Box\n  def go(text) = text.send(text.empty? ? :sub : :gsub, \"a\", \"b\")\nend\n", "c = Crate.new; c.run; c.title"],
  "chosen_named" => [fill.("Crate", "  def go(way) = send(way ? :fill : :title, { k: 1 })\n"), "c = Crate.new; c.go(true); c.title"],
  "chosen_case" => [fill.("Crate", "  def go(way) = send(case way when 1 then :title else (way; :fill) end, { k: 1 })\n"), "c = Crate.new; c.go(2); c.title"],
  "chosen_or" => [fill.("Crate", "  def go(way) = send(way ? (nil || :fill) : :title, { k: 1 })\n"), "c = Crate.new; c.go(true); c.title"],
  "chosen_rescue" => [fill.("Crate", "  def go(way) = send(way ? (raise rescue :fill) : :title, { k: 1 })\n"), "c = Crate.new; c.go(true); c.title"],
  "rows_right" => [title.("class Box\n  ROWS = { size: 1 }\n  ROWS.each { |name, value| define_method(name) { value } }\nend\n"), "Crate.new.title"],
  "rows_named" => [title.("ROWS = { title: 1 }\nROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_value" => [title.("ROWS = { a: :title }\nROWS.each { |_, name| Crate.define_method(name) { 1 } }\n"), "Crate.new.title"],
  "rows_added" => [title.("ROWS = { size: 1 }\nROWS[:title] = 1\nROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_added_or" => [title.("ROWS = { size: 1 }\nROWS[:title] ||= 1\nROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_by_constants" => [title.("module Rows\n  ROWS = { size: 1 }\nend\nRows.constants.each { |name| Rows.const_get(name)[:title] = 1 }\nRows::ROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_changed_text" => [title.("ROWS = { a: +\"size\" }\nROWS.fetch(:a).replace(\"title\")\nROWS.each { |_, name| Crate.define_method(name) { 1 } }\n"), "Crate.new.title"],
  "rows_changed_plain_text" => [title.("ROWS = { a: \"size\" }\nROWS.fetch(:a).replace(\"title\")\nROWS.each { |_, name| Crate.define_method(name) { 1 } }\n"), "Crate.new.title"],
  "rows_each_given" => [title.("ROWS = { size: 1 }\nROWS.each_pair { |_, _| 1 }.store(:title, 1)\nROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_in_a_method" => [title.("module Rows\n  ROWS = { size: 1 }\n  def self.all = ROWS\nend\nRows.all[:title] = 1\nRows::ROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_last_statement" => [title.("module Rows\n  ROWS = { size: 1 }\n  def self.all\n    ROWS.each { |_, _| 1 }\n  end\nend\nRows.all[:title] = 1\nRows::ROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_class_value" => [title.("ROWS = { size: 1 }\nmade = class Tin\n  ROWS.each { |_, _| 1 }\nend\nmade[:title] = 1\nROWS.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_index" => [title.("ROWS = { title: 1 }\nROWS.each_with_index { |(name, _), at| Crate.define_method(name) { at } }\n"), "Crate.new.title"],
  "rows_keys" => [title.("ROWS = { title: 1 }\nROWS.keys.each { |name| Crate.define_method(name) { 1 } }\n"), "Crate.new.title"],
  "rows_local" => [title.("rows = { size: 1 }\nrows[:title] = 1\nrows.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_splat" => [title.("MORE = { title: 1 }\n{ size: 1, **MORE }.each { |name, value| Crate.define_method(name) { value } }\n"), "Crate.new.title"],
  "rows_values_at" => [title.("ROWS = { a: :title }\nROWS.values.each { |name| Crate.define_method(name) { 1 } }\n"), "Crate.new.title"],
  "block_right" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nclass Box\nend\nRuns.on(Box) { def size = 1 }\n"), "Crate.new.title"],
  "block_named" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { def title = 1 }\n"), "Crate.new.title"],
  "block_include" => ["class Base\n  def title = \"a\"\nend\nclass Crate < Base\n  def read = title\nend\nmodule Loud\n  def title = 1\nend\nmodule Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { include Loud }\n", "Crate.new.read", "Crate#read"],
  "block_prepend" => [title.("module Loud\n  def title = 1\nend\nmodule Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { prepend Loud }\n"), "Crate.new.title"],
  "block_sent" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { send(:define_method, \"ti\#{:tle}\") { 1 } }\n"), "Crate.new.title"],
  "block_eval" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { eval([\"def title\", \" = 1\"].join) }\n"), "Crate.new.title"],
  "block_made_by_eval" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate, &eval([\"proc { def title\", \" = 1 }\"].join))\n"), "Crate.new.title"],
  "block_alias" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { alias_method :title, :hash }\n"), "Crate.new.title"],
  "block_undef" => ["class Base\n  def title = 1\nend\nclass Crate < Base\n  def title = \"a\"\nend\nmodule Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { remove_method :title }\n", "Crate.new.title"],
  "block_attr" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { attr_reader :title }\n"), "Crate.new.title"],
  "block_macro" => [title.("class Crate\n  def self.gives(name) = define_method(name) { 1 }\nend\nmodule Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nRuns.on(Crate) { gives :title }\n"), "Crate.new.title"],
  "block_method_object" => [title.("module Runs\n  def self.on(who, &body) = who.class_eval(&body)\nend\nmodule Body\n  def self.go(who) = who.define_method(:title) { 1 }\nend\nRuns.on(Crate, &Body.method(:go))\n"), "Crate.new.title"],
  "prepend_word" => [title.("module Loud\n  def title = 1\nend\nHOW = \"prepend\"\nCrate.send(HOW, Loud)\n"), "Crate.new.title"],
  "prepend_option" => [title.("module Loud\n  def title = 1\nend\nmodule Runs\n  def self.use(on, mod, how:) = on.send(how, mod)\nend\nRuns.use(Crate, Loud, how: :prepend)\n"), "Crate.new.title"],
  "prepend_option_struct" => [title.("module Loud\n  def title = 1\nend\nPlan = Struct.new(:how, keyword_init: true)\nCrate.send(Plan.new(how: :prepend).how, Loud)\n"), "Crate.new.title"],
  "prepend_option_data" => [title.("module Loud\n  def title = 1\nend\nPlan = Data.define(:how)\nCrate.public_send(Plan.new(how: :prepend).how, Loud)\n"), "Crate.new.title"],
  "prepend_option_hash" => [title.("module Loud\n  def title = 1\nend\nplan = Hash.new.merge(how: :prepend)\nCrate.public_send(plan[:how], Loud)\n"), "Crate.new.title"],
  "prepend_key" => [title.("module Loud\n  def title = 1\nend\n{ prepend: Loud }.each { |how, mod| Crate.send(how, mod) }\n"), "Crate.new.title"],
  "prepend_when" => [title.("module Loud\n  def title = 1\nend\ndef put(how, mod) = (case how when \"prepend\" then Crate.send(how, mod) end)\nput(gets_how = [\"pre\", \"pend\"].join, Loud)\n"), "Crate.new.title"],
  "prepend_include" => [title.("module Loud\n  def title = 1\nend\ndef put(how, mod) = (Crate.send(how, mod) if [\"prepend\"].include?(how))\nput([\"pre\", \"pend\"].join, Loud)\n"), "Crate.new.title"]
}.freeze
only = ENV["ONLY"].to_s.split(",")
CASES = FORMS.select { |name, _| only.empty? || only.include?(name) }.map { |name, (source, value, target)| [name, source, value, target || "Crate#title"] }.freeze
