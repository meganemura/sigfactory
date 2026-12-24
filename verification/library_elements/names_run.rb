# frozen_string_literal: true

# What the sends of a library may pass to an app's `load`, by LibraryCalls of CHECKOUT, for texts that Ruby runs too: each form ends with a send
# of the computed name `load`. MISSED says that no call was found for it.
#
#   CHECKOUT=<sigfactory> bundle exec ruby names_run.rb
require "json"
require "open3"
$LOAD_PATH.unshift "#{ENV.fetch("CHECKOUT")}/lib"
require "sigfactory/library_calls"
CALLS = Sigfactory::LibraryCalls
SENDER = "class Pager\n  DEFAULT = { search: :search }\n  def go(model, term) = model.send(DEFAULT[:search], term)\nend\n"
RUN = "Pager.new.go(Page, 1)\n"
def missed(texts)
  shared = CALLS.shared(texts)
  texts.all? { |text| CALLS.in(text, { "load" => ["Page"] }, Set["Object"], CALLS::SENDS, Sigfactory::LibraryValues.none(["load"]), [//], shared.tables, shared.injectors).fetch("load", []).empty? }
end
HEAD = "def pick = %w[lo ad].join.to_sym\nclass Page\n  def self.load(x) = puts(\"RAN\")\n  def self.search(x) = puts(\"other\")\n  def self.all(x) = puts(\"other\")\nend\n"
forms = {
  "control: a fill" => [[SENDER, "Pager::DEFAULT[:search] = pick\n"], RUN],
  "a namesake of the path, read" => [["module Kit\n  class Base\n    DEFAULT = { search: pick }\n  end\n  class Pager < Base\n  end\n  def self.go(model, term) = model.send(Pager::DEFAULT[:search], term)\nend\n", "class Pager\n  DEFAULT = { search: :search }\nend\n"], "Kit.go(Page, 1)\n"],
  "a namesake of the path, filled" => [[SENDER, "module Kit\n  class Sub < ::Pager\n  end\n  Sub::DEFAULT[:search] = pick\nend\n", "class Sub\n  DEFAULT = {}\nend\n"], RUN],
  "a class of a path in a module" => [["module Kit\n  class Pager\n    DEFAULT ||= { search: :search }\n    def go(model, term) = model.send(DEFAULT[:search], term)\n  end\nend\n", "module Kit\n  class Pager\n  end\nend\nmodule Foo\n  class Kit::Pager\n    DEFAULT = { search: pick }\n  end\nend\n"], "Kit::Pager.new.go(Page, 1)\n", [1, 0]],
  "a string changed in place" => [["class Pager\n  DEFAULT = { search: +\"search\" }\n  def go(model, term) = model.send(DEFAULT[:search], term)\nend\n", "Pager::DEFAULT[:search].replace(pick.to_s)\n"], RUN],
  "fetch with a default, the key never written" => [["class Pager\n  DEFAULT = { limit: 20 }\n  def one = 1.then { send(DEFAULT[:search], 1) }\n  def go(model, term) = model.send(DEFAULT.fetch(:search, pick), term)\nend\n"], RUN],
  "an element of an element" => [["class Pager\n  DEFAULT = { a: { search: :search } }\n  def go(model, term) = model.send(DEFAULT[:a][:search], term)\nend\n", "Pager::DEFAULT[:a][:search] = pick\n"], RUN],
  "an element's list grows" => [["class Pager\n  DEFAULT = { a: [] }\n  def go(model, term) = model.send(DEFAULT[:a].first, term)\nend\n", "Pager::DEFAULT[:a] << pick\n"], RUN],
  "a lambda as the element" => [["class Pager\n  DEFAULT = { search: -> { pick } }\n  def go(model, term) = model.send(DEFAULT[:search].call, term)\nend\n"], RUN],
  "a method gives the hash" => [["class Pager\n  DEFAULT = { search: :search }\n  def self.options = DEFAULT\n  def go(model, term) = model.send(DEFAULT[:search], term)\nend\n", "Pager.options[:search] = pick\n"], RUN],
  "a second constant" => [[SENDER, "class Pager\n  OPTIONS = DEFAULT\n  OPTIONS[:search] = pick\nend\n"], RUN],
  "const_get by a computed name" => [[SENDER, "Pager.constants.each { |name| Pager.const_get(name)[:search] = pick }\n"], RUN],
  "const_set in a loop" => [[SENDER, "%i[DEFAULT].each { |name| Pager.send(:remove_const, name)\nPager.const_set(name, { search: pick }) }\n"], RUN],
  "a block that fills" => [[SENDER, "Pager::DEFAULT.each_with_object(Pager::DEFAULT) { |(key, _), all| all[key] = pick }\n"], RUN],
  "the app fills it by a computed name (the app's text is not read)" => [[SENDER], "Pager::DEFAULT[:search] = pick\n#{RUN}"],
  "answers: a def that a computed name makes" => [["class Good\n  def self.should_method = :search\nend\nclass Bad\nend\n%w[should].each { |n| Bad.define_singleton_method(\"\#{n}_method\") { pick } }\n", "module Kit\n  class << self\n    attr_accessor :last\n  end\nend\nGo = ->(on, model) { Kit.last = on; model.send(Kit.last.should_method, 1) }\n"], "Go.call(Bad, Page)\n"],
  "answers: method_missing" => [["class Good\n  def self.should_method = :search\nend\nclass Bad\n  def self.method_missing(*) = pick\n  def self.respond_to_missing?(*) = true\nend\n", "module Kit\n  class << self\n    attr_accessor :last\n  end\nend\nGo = ->(on, model) { Kit.last = on; model.send(Kit.last.should_method, 1) }\n"], "Go.call(Bad, Page)\n"],
  "answers: a method of Ruby's own" => [["class Good\n  def to_sym = :search\nend\n", "module Kit\n  class << self\n    attr_accessor :last\n  end\nend\nGo = ->(on, model) { Kit.last = on; model.send(Kit.last.to_sym, 1) }\n"], "Go.call(\"lo\" + \"ad\", Page)\n"],
  "answers: the name of a method object" => [["class Good\n  def original_name = :search\nend\n", "module Kit\n  class << self\n    attr_accessor :last\n  end\nend\nGo = ->(on, model) { Kit.last = on; model.send(Kit.last.original_name, 1) }\n"], "Go.call(Page.method(\"lo\" + \"ad\"), Page)\n"],
  "answers: an OpenStruct" => [["class Good\n  def self.should_method = :search\nend\n", "module Kit\n  class << self\n    attr_accessor :last\n  end\nend\nGo = ->(on, model) { Kit.last = on; model.send(Kit.last.should_method, 1) }\n"], "require \"ostruct\"\nGo.call(OpenStruct.new(should_method: pick), Page)\n"],
  "answers: a class of the app defines it (the app's text is not read)" => [["class Good\n  def self.should_method = :search\nend\n", "module Kit\n  class << self\n    attr_accessor :last\n  end\nend\nGo = ->(on, model) { Kit.last = on; model.send(Kit.last.should_method, 1) }\n"], "class Loud\n  def self.should_method = pick\nend\nGo.call(Loud, Page)\n"],
  "answers: a def that gives a string changed later" => [["class Good\n  def self.should_method = \"search\"\nend\n", "module Kit\n  class << self\n    attr_accessor :last\n  end\nend\nGo = ->(on, model) { Kit.last = on; model.send(Kit.last.should_method.sub(/.*/, pick.to_s), 1) }\n"], "Go.call(Good, Page)\n"]
}
forms.each do |name, (texts, run, order)|
  out, = Open3.capture2e("ruby", "-W0", "-e", HEAD + (order ? order.map { texts[_1] } : texts).join + run)
  puts "#{(out.include?("RAN") ? (missed(texts) ? "MISSED" : "found") : "NOT RUN #{out[0, 160]}").ljust(8)} #{name}"
end
