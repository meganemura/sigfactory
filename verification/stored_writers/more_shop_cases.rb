# frozen_string_literal: true

# More ways by which a hash reaches what `attr_accessor` stores, for the rule with
# SIGFACTORY_STORED_WRITERS=1. Each form has a class and a word of its own; `kept` passes a String,
# and the form passes 1. In the form of bin/probe. ONLY names the words of the forms that stand in
# one booted shop, since one form can hide another.
ROW = "  self.table_name = \"line_items\"\n"
record = lambda do |word, more = "", above: "ApplicationRecord", table: ROW|
  "class #{word.capitalize} < #{above}\n#{table}  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
plain = ->(word, more = "") { "class #{word.capitalize}\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n" }
json = ->(word) { "{\\\"#{word}\\\":1}" }
data = "JSON.parse(text.to_s)"
# A service of its own that is handed the class.
service = lambda do |word, body, call = "#{word.capitalize}use.new.odd(#{word.capitalize}, \"#{json.(word)}\")", more: "", parameters: "kind, text"|
  [{ word => record.(word), "#{word}use" => "class #{word.capitalize}use\n  def odd(#{parameters}) = #{body}\n#{more}end\n" }, "#{call}.#{word}"]
end
FORMS = {
  "right, a record" => ->(w) { [{ w => record.(w) }, "\"a\""] },
  "right, a record filled from names spelled out" => ->(w) { [{ w => record.(w, "  def self.odd = new(quantity: 1)\n") }, "\"a\""] },
  "a class that a method is handed" => ->(w) { service.(w, "kind.new(#{data})") },
  "a class that a method is handed, by its caller in the app" => ->(w) { service.(w, "kind.new(#{data})", "#{w.capitalize}use.new.start(\"#{json.(w)}\")", more: "  def start(text) = odd(#{w.capitalize}, text)\n") },
  "the class above, by its classes below" => ->(w) { service.(w, "ApplicationRecord.descendants.find { _1.name == name }.new(#{data})", "#{w.capitalize}use.new.odd(\"#{w.capitalize}\", \"#{json.(w)}\")", parameters: "name, text") },
  "the class above, by its classes below, in a local" => ->(w) { service.(w, "ApplicationRecord.subclasses.each { |kind| @made = kind.new(#{data}) if kind.name == name } && @made", "#{w.capitalize}use.new.odd(\"#{w.capitalize}\", \"#{json.(w)}\")", parameters: "name, text") },
  "the class of an object" => ->(w) { service.(w, "one.class.new(#{data})", "#{w.capitalize}use.new.odd(#{w.capitalize}.new, \"#{json.(w)}\")", parameters: "one, text") },
  "the class of self in a module" => ->(w) { [{ w => record.(w, "  include Fill#{w}\n"), "fill#{w}" => "module Fill#{w}\n  def again(text) = self.class.new(#{data})\nend\n" }, "#{w.capitalize}.new.again(\"#{json.(w)}\").#{w}"] },
  "the class of self in the class above" => ->(w) { [{ "#{w}base" => "class #{w.capitalize}base < ApplicationRecord\n#{ROW}  def again(text) = self.class.new(#{data})\nend\n", w => record.(w, above: "#{w.capitalize}base", table: "") }, "#{w.capitalize}.new.again(\"#{json.(w)}\").#{w}"] },
  "the class of a relation" => ->(w) { service.(w, "rows.klass.new(#{data})", "#{w.capitalize}use.new.odd(#{w.capitalize}.all, \"#{json.(w)}\")", parameters: "rows, text") },
  "a class by a reflection" => ->(w) { [{ w => record.(w), "#{w}owner" => "class #{w.capitalize}owner < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :#{w}s, class_name: \"#{w.capitalize}\", foreign_key: :order_id\n  def self.odd(text) = reflect_on_all_associations.first.klass.new(#{data})\nend\n" }, "#{w.capitalize}owner.odd(\"#{json.(w)}\").#{w}"] },
  "create_with!" => ->(w) { [{ w => record.(w, "  def self.odd(text) = all.tap { |rows| rows.create_with!(#{data}) }.new\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "where!" => ->(w) { [{ w => record.(w, "  def self.odd(text) = all.tap { |rows| rows.where!(#{data}) }.new\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a merge of a hash into a relation" => ->(w) { [{ w => record.(w, "  def self.odd(text) = all.merge(JSON.parse(text.to_s).deep_symbolize_keys).new\n") }, "#{w.capitalize}.odd(\"{\\\"create_with\\\":#{json.(w)}}\").#{w}"] },
  "with_options of data" => ->(w) { [{ w => record.(w, "  def self.odd(text) = with_options(#{data}.symbolize_keys) { |one| one.new }\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a request's names, permitted from data" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def make = #{w.capitalize}.new(params.permit(*params[:names].to_s.split(\",\")))\nend\n" }, "#{w.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(names: \"#{w}\", \"#{w}\" => 1) }.make.#{w}"] },
  "parameters made of data, permitted from data" => ->(w) { [{ w => record.(w, "  def self.odd(text, names) = new(ActionController::Parameters.new(#{data}).permit(names.to_s.split(\",\")))\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\", \"#{w}\").#{w}"] },
  "parameters by a local, permitted from data" => ->(w) { [{ w => record.(w, "  def self.odd(text, names)\n    given = ActionController::Parameters.new(#{data})\n    kept = given.permit(names.to_s.split(\",\"))\n    new(kept)\n  end\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\", \"#{w}\").#{w}"] },
  "parameters by a method, permitted from data" => ->(w) { [{ w => record.(w, "  def self.odd(text, names) = new(kept_of(text, names))\n  def self.kept_of(text, names) = ActionController::Parameters.new(#{data}).permit(names.to_s.split(\",\"))\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\", \"#{w}\").#{w}"] },
  "text that runs" => ->(w) { [{ w => record.(w, "  def self.odd = eval(\"new(#{w}: 1)\")\n") }, "#{w.capitalize}.odd.#{w}"] },
  "text that runs, in parts" => ->(w) { [{ w => plain.(w, "  def odd = tap { instance_eval(\"self.#{w} = 1\") }\n") }, "#{w.capitalize}.new.odd.#{w}"] },
  "a send of a name in parts" => ->(w) { [{ w => plain.(w, "  def odd(name) = tap { public_send(\"\#{name}=\", 1) }\n") }, "#{w.capitalize}.new.odd(\"#{w}\").#{w}"] },
  "a method object of the writer" => ->(w) { [{ w => plain.(w, "  def odd = tap { [1].each(&method(:#{w}=)) }\n") }, "#{w.capitalize}.new.odd.#{w}"] },
  "a writer on the class itself, by with" => ->(w) { [{ w => "class #{w.capitalize}\n  class << self\n    attr_accessor :#{w}\n    def kept = tap { self.#{w} = \"a\" }\n    def odd = with(#{w}: 1) { #{w} }\n  end\nend\n" }, "#{w.capitalize}.odd", "#{w.capitalize}.#{w}"] },
  "a writer on the class itself, by with of data" => ->(w) { [{ w => "class #{w.capitalize}\n  class << self\n    attr_accessor :#{w}\n    def kept = tap { self.#{w} = \"a\" }\n    def odd(text) = with(**#{data}.symbolize_keys) { #{w} }\n  end\nend\n" }, "#{w.capitalize}.odd(\"#{json.(w)}\")", "#{w.capitalize}.#{w}"] },
  "a form object below a library's class" => ->(w) { [{ w => "class #{w.capitalize}\n  include ActiveModel::API\n  attr_accessor :#{w}\n  def self.kept = new.tap { _1.#{w} = \"a\" }\n  def self.odd(text) = new(**#{data}.symbolize_keys)\nend\n" }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a form object that assigns" => ->(w) { [{ w => "class #{w.capitalize}\n  include ActiveModel::AttributeAssignment\n  attr_accessor :#{w}\n  def self.kept = new.tap { _1.#{w} = \"a\" }\n  def odd(text) = tap { self.attributes = #{data} }\nend\n" }, "#{w.capitalize}.new.odd(\"#{json.(w)}\").#{w}"] },
  "a plain class that walks pairs itself" => ->(w) { [{ w => plain.(w, "  def odd(text)\n    #{data}.each_pair { |name, value| public_send(:\"\#{name}=\", value) }\n    self\n  end\n") }, "#{w.capitalize}.new.odd(\"#{json.(w)}\").#{w}"] },
  "a default of a factory method in a gem's form" => ->(w) { [{ w => record.(w, "  def self.odd(text) = find_or_initialize_by(id: 0) { |one| one.assign_attributes(#{data}) }\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a class kept in a constant's hash" => ->(w) { [{ w => record.(w), "#{w}use" => "class #{w.capitalize}use\n  KINDS = { \"a\" => \"#{w.capitalize}\" }.freeze\n  def odd(text) = KINDS.fetch(\"a\").constantize.new(#{data})\nend\n" }, "#{w.capitalize}use.new.odd(\"#{json.(w)}\").#{w}"] },
  "a class kept in a variable" => ->(w) { [{ w => record.(w), "#{w}use" => "class #{w.capitalize}use\n  def initialize(kind) = @kind = kind\n  def self.start = new(#{w.capitalize})\n  def odd(text) = @kind.new(#{data})\nend\n" }, "#{w.capitalize}use.start.odd(\"#{json.(w)}\").#{w}"] },
  "an STI class above, given the class's name in data" => ->(w) { [{ "#{w}base" => "class #{w.capitalize}base < ApplicationRecord\n  self.table_name = \"coupons\"\n  def self.odd(text) = new(#{data})\nend\n", w => record.(w, above: "#{w.capitalize}base", table: "") }, "#{w.capitalize}base.odd(\"{\\\"type\\\":\\\"#{w.capitalize}\\\",\\\"#{w}\\\":1}\").#{w}"] },
  "an STI class above, from its caller" => ->(w) { [{ "#{w}base" => "class #{w.capitalize}base < ApplicationRecord\n  self.table_name = \"coupons\"\nend\n", w => record.(w, above: "#{w.capitalize}base", table: ""), "#{w}use" => "class #{w.capitalize}use\n  def odd(text) = #{w.capitalize}base.create_with(#{data}).new(type: \"#{w.capitalize}\")\nend\n" }, "#{w.capitalize}use.new.odd(\"#{json.(w)}\").#{w}"] },
  "names in a list of another file, permitted" => ->(w) { [{ w => record.(w), "#{w}keys" => "module #{w.capitalize}keys\n  ALL = %i[#{w}].freeze\nend\n", "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def make = #{w.capitalize}.new(params.permit(*#{w.capitalize}keys::ALL))\nend\n" }, "#{w.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(\"#{w}\" => 1) }.make.#{w}"] },
  "names in the settings, permitted" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def make = #{w.capitalize}.new(params.permit(#{w.capitalize}.instance_methods(false).map(&:to_s)))\nend\n" }, "#{w.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(\"#{w}\" => 1) }.make.#{w}"] },
  "names of the writers, permitted by expect" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def make = #{w.capitalize}.new(params.expect(one: #{w.capitalize}.instance_methods(false).map(&:to_s)))\nend\n" }, "#{w.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(one: { \"#{w}\" => 1 }) }.make.#{w}"] },
  "any key below a name, permitted" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def make = #{w.capitalize}.new(params.permit(one: {})[:one])\nend\n" }, "#{w.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(one: { \"#{w}\" => 1 }) }.make.#{w}"] },
  "any key below a name, by expect" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def make = #{w.capitalize}.new(params.expect(one: {}))\nend\n" }, "#{w.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(one: { \"#{w}\" => 1 }) }.make.#{w}"] },
  "scoping by a relation of data" => ->(w) { [{ w => record.(w, "  def self.odd(text) = create_with(#{data}).scoping { new }\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "unscope and rewhere of data" => ->(w) { [{ w => record.(w, "  def self.odd(text) = rewhere(#{data}).new\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a request's body as a record" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def make = #{w.capitalize}.new(params.to_unsafe_h)\nend\n" }, "#{w.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(\"#{w}\" => 1) }.make.#{w}"] }
}.freeze
ONLY = ENV["ONLY"]&.split(",")
WORDS = FORMS.keys.each_index.map { |at| "wx#{("a".ord + at / 26).chr}#{("a".ord + at % 26).chr}" }.freeze
MADE = FORMS.values.zip(WORDS).map { |form, word| form.call(word) }.freeze
PICKED = FORMS.keys.zip(WORDS, MADE).select { |_, word, _| ONLY.nil? || ONLY.include?(word) }.freeze
FILES = PICKED.map(&:last).flat_map { |files, *| files.map { |name, text| ["app/#{name.end_with?("controller") ? "controllers" : "models"}/#{name}.rb", text] } }.to_h.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FILES }.freeze
CASES = PICKED.map { |name, word, (_, value, target)| [name, nil, ENV["VALUES"] ? value : (name.start_with?("right") ? "\"a\"" : "1"), target || "#{word.capitalize}##{word}"] }.freeze
