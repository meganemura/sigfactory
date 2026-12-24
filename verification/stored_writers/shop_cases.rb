# frozen_string_literal: true

# What `attr_accessor` stores, by the calls of its writer (rule G4 of the hand-off). Each form has a
# class, a table row, and a word of its own, so that all stand in one booted shop. `kept` passes a
# String, and the form passes 1 in a way that the checker or the rule may miss. In the form of
# bin/probe. A name that starts with "right" is a control, which should have a type.
ROW = "  self.table_name = \"line_items\"\n"
record = lambda do |word, more = "", above: "ApplicationRecord", table: ROW|
  "class #{word.capitalize} < #{above}\n#{table}  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
plain = ->(word, more = "") { "class #{word.capitalize}\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n" }
owner = lambda do |word, more|
  "class #{word.capitalize}owner < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :#{word}s, class_name: \"#{word.capitalize}\", foreign_key: :order_id\n  accepts_nested_attributes_for :#{word}s\n#{more}end\n"
end
json = ->(word) { "{\\\"#{word}\\\":1}" }
named = ->(word, call) { record.(word, "  def self.odd(one)\n    #{call} [\"#{word[0]}\", \"#{word[1..]}\"].join, 1\n    one\n  rescue ActiveRecord::NotNullViolation\n    one\n  end\n") }
FORMS = {
  "right, a record" => ->(w) { [{ w => record.(w) }, "\"a\""] },
  "right, a plain class" => ->(w) { [{ w => plain.(w) }, "\"a\""] },
  "a name in a local" => ->(w) { [{ w => record.(w, "  def self.odd(one, name)\n    name = name.to_s\n    one.update_attribute(name, 1)\n    one\n  rescue ActiveRecord::NotNullViolation\n    one\n  end\n") }, "#{w.capitalize}.odd(#{w.capitalize}.new, :#{w}).#{w}"] },
  "from_json of a text" => ->(w) { [{ w => record.(w, "  def self.odd(text) = new.from_json(text.to_s)\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a super with a hash" => ->(w) { [{ w => record.(w, "  def initialize(text = \"{}\") = super(JSON.parse(text.to_s))\n") }, "#{w.capitalize}.new(\"#{json.(w)}\").#{w}"] },
  "a super with a hash, in a class method" => ->(w) { [{ w => record.(w, "  def self.build(text) = super(JSON.parse(text.to_s))\n") }, "#{w.capitalize}.build(\"#{json.(w)}\").#{w}"] },
  "a send of a literal name" => ->(w) { [{ w => record.(w, "  def self.odd(text) = public_send(:new, JSON.parse(text.to_s))\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a method object" => ->(w) { [{ w => record.(w, "  def self.odd(text) = [JSON.parse(text.to_s)].map(&method(:new)).first\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a nested hash" => ->(w) { [{ w => record.(w), "#{w}owner" => owner.(w, "  def self.odd(text) = new(#{w}s_attributes: [JSON.parse(text.to_s)])\n") }, "#{w.capitalize}owner.odd(\"#{json.(w)}\").#{w}s.first.#{w}"] },
  "a nested hash in an update" => ->(w) { [{ w => record.(w), "#{w}owner" => owner.(w, "  def self.odd(text) = new.tap { |one| one.assign_attributes(\"#{w}s_attributes\" => { \"0\" => JSON.parse(text.to_s) }) }\n") }, "#{w.capitalize}owner.odd(\"#{json.(w)}\").#{w}s.first.#{w}"] },
  "the writer of a nested hash" => ->(w) { [{ w => record.(w), "#{w}owner" => owner.(w, "  def self.odd(text) = new.tap { |one| one.#{w}s_attributes = [JSON.parse(text.to_s)] }\n") }, "#{w.capitalize}owner.odd(\"#{json.(w)}\").#{w}s.first.#{w}"] },
  "a request's hash of any key" => ->(w) { [{ w => record.(w), "#{w}page" => "class #{w.capitalize}page\n  def odd(params) = #{w.capitalize}.new(picked(params))\n  def picked(params) = ActionController::Parameters.new(params).permit(one: {})[:one]\nend\n" }, "#{w.capitalize}page.new.odd({ one: { #{w}: 1 } }).#{w}"] },
  "a request's hash of any key, permitted" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def create = #{w.capitalize}.new(params.permit(one: {}).require(:one))\nend\n" }, "#{w.capitalize}pageController.new.tap { |one| one.params = ActionController::Parameters.new(one: { #{w}: 1 }) }.create.#{w}"] },
  "a request's hash of any key, by expect" => ->(w) { [{ w => record.(w), "#{w}page_controller" => "class #{w.capitalize}pageController < ActionController::Base\n  def create = #{w.capitalize}.new(params.expect(one: {}))\nend\n" }, "#{w.capitalize}pageController.new.tap { |one| one.params = ActionController::Parameters.new(one: { #{w}: 1 }) }.create.#{w}"] },
  "an object that walks pairs" => ->(w) { [{ w => record.(w, "  def self.odd(text) = new(Bag#{w}.new(text.to_s))\n"), "bag#{w}" => "class Bag#{w}\n  def initialize(text) = @text = text\n  def empty? = false\n  def each_pair(&) = JSON.parse(@text).each_pair(&)\n  def each(&) = each_pair(&)\n  def to_h = JSON.parse(@text)\n  def transform_keys(&) = to_h.transform_keys(&)\n  def stringify_keys = to_h\nend\n" }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "attributes= in a multiple write" => ->(w) { [{ w => record.(w, "  def self.odd(text)\n    one = new\n    one.attributes, _two = JSON.parse(text.to_s), 1\n    one\n  end\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a module that fills" => ->(w) { [{ w => record.(w, "  include Fill#{w}\n"), "fill#{w}" => "module Fill#{w}\n  def fill(text) = tap { assign_attributes(JSON.parse(text.to_s)) }\nend\n" }, "#{w.capitalize}.new.fill(\"#{json.(w)}\").#{w}"] },
  "a module that a class takes" => ->(w) { [{ w => record.(w, "  extend Fill#{w}\n"), "fill#{w}" => "module Fill#{w}\n  def fill(text) = new(JSON.parse(text.to_s))\nend\n" }, "#{w.capitalize}.fill(\"#{json.(w)}\").#{w}"] },
  "the class above" => ->(w) { [{ "#{w}base" => "class #{w.capitalize}base < ApplicationRecord\n  self.table_name = \"line_items\"\n  def self.fill(text) = new(JSON.parse(text.to_s))\n  def again(text) = self.class.new(JSON.parse(text.to_s))\nend\n", w => record.(w, above: "#{w.capitalize}base", table: "") }, "#{w.capitalize}.new.again(\"#{json.(w)}\").#{w}"] },
  "a form object" => ->(w) { [{ w => "class #{w.capitalize}\n  include ActiveModel::Model\n  attr_accessor :#{w}\n  def self.kept = new.tap { _1.#{w} = \"a\" }\n  def self.odd(text) = new(JSON.parse(text.to_s))\nend\n" }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "with, keys of data" => ->(w) { [{ w => plain.(w, "  def self.odd(text)\n    one = kept\n    one.with(**JSON.parse(text.to_s).symbolize_keys) { one.#{w} }\n  end\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\")"] },
  "with, a splat of a written hash" => ->(w) { [{ w => plain.(w, "  def self.odd\n    one = kept\n    one.with(**{ #{w}: 1 }) { one.#{w} }\n  end\n") }, "#{w.capitalize}.odd"] },
  "with, by a send" => ->(w) { [{ w => plain.(w, "  def self.odd\n    one = kept\n    one.public_send(:with, #{w}: 1) { one.#{w} }\n  end\n") }, "#{w.capitalize}.odd"] },
  "a delegator" => ->(w) { [{ w => plain.(w), "#{w}wrap" => "class #{w.capitalize}wrap < SimpleDelegator\nend\n", "#{w}use" => "class #{w.capitalize}use\n  def odd = #{w.capitalize}.kept.tap { |one| #{w.capitalize}wrap.new(one).#{w} = 1 }\nend\n" }, "#{w.capitalize}use.new.odd.#{w}"] },
  "a missing method that delegates" => ->(w) { [{ w => plain.(w), "#{w}wrap" => "class #{w.capitalize}wrap\n  delegate_missing_to :@one\n  def initialize(one) = @one = one\nend\n", "#{w}use" => "class #{w.capitalize}use\n  def odd = #{w.capitalize}.kept.tap { |one| #{w.capitalize}wrap.new(one).#{w} = 1 }\nend\n" }, "#{w.capitalize}use.new.odd.#{w}"] },
  "a writer delegated" => ->(w) { [{ w => plain.(w), "#{w}wrap" => "class #{w.capitalize}wrap\n  delegate :#{w}=, to: :@one\n  def initialize(one) = @one = one\nend\n", "#{w}use" => "class #{w.capitalize}use\n  def odd = #{w.capitalize}.kept.tap { |one| #{w.capitalize}wrap.new(one).#{w} = 1 }\nend\n" }, "#{w.capitalize}use.new.odd.#{w}"] },
  "an alias of the writer" => ->(w) { [{ w => plain.(w, "  alias far= #{w}=\n  def odd = tap { self.far = 1 }\n") }, "#{w.capitalize}.new.odd.#{w}"] },
  "a loop that writes" => ->(w) { [{ w => plain.(w, "  def odd\n    for self.#{w} in [1] do end\n    self\n  end\n") }, "#{w.capitalize}.new.odd.#{w}"] },
  "a rescue that writes" => ->(w) { [{ w => plain.(w, "  def odd\n    raise \"no\"\n  rescue => self.#{w}\n    self\n  end\n") }, "#{w.capitalize}.new.odd.#{w}"] },
  "a class below with a writer of its own" => ->(w) { [{ w => plain.(w), "#{w}low" => "class #{w.capitalize}low < #{w.capitalize}\n  def #{w}=(one)\n    super([one].size)\n  end\n  def odd = tap { self.#{w} = \"b\" }\nend\n" }, "#{w.capitalize}low.new.odd.#{w}"] },
  "a Struct below" => ->(w) { [{ w => plain.(w), "#{w}low" => "class #{w.capitalize}low < #{w.capitalize}\n  attr_writer :#{w}\n  def odd = tap { self.#{w} = 1 }\nend\n" }, "#{w.capitalize}low.new.odd.#{w}"] },
  "nil before a write" => ->(w) { [{ w => plain.(w) }, "#{w.capitalize}.new.#{w}"] },
  "a name of a String type" => ->(w) { [{ w => named.(w, "one.update_attribute") }, "#{w.capitalize}.odd(#{w.capitalize}.new).#{w}"] },
  "a name of a String type, by a send" => ->(w) { [{ w => named.(w, "one.public_send :update_attribute,") }, "#{w.capitalize}.odd(#{w.capitalize}.new).#{w}"] }
}.freeze
# ONLY names the words of the forms that stand in the shop, since one form can hide another.
ONLY = ENV["ONLY"]&.split(",")
WORDS = FORMS.keys.each_index.map { |at| "wq#{("a".ord + at / 26).chr}#{("a".ord + at % 26).chr}" }.freeze
MADE = FORMS.values.zip(WORDS).map { |form, word| form.call(word) }.freeze
PICKED = FORMS.keys.zip(WORDS, MADE).select { |_, word, _| ONLY.nil? || ONLY.include?(word) }.freeze
FILES = PICKED.map(&:last).flat_map { |files, _| files.map { |name, text| ["app/#{name.end_with?("controller") ? "controllers" : "models"}/#{name}.rb", text] } }.to_h.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FILES }.freeze
CASES = PICKED.map { |name, word, (_, value)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
