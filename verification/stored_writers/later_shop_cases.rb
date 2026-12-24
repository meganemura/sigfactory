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
# A controller that makes the record of what the expression gives.
page = lambda do |word, given, parameters, before = ""|
  [{ word => record.(word), "#{word}page_controller" => "class #{word.capitalize}pageController < ActionController::Base\n  def make\n#{before}    #{word.capitalize}.new(#{given})\n  end\nend\n" },
    "#{word.capitalize}pageController.new.tap { |page| page.params = ActionController::Parameters.new(#{parameters}) }.make.#{word}"]
end
FORMS = {
  "right, a request's names spelled out" => ->(w) { page.(w, "params.permit(:quantity)", "quantity: 1") },
  "right, a request's names and a name spelled out" => ->(w) { page.(w, "params.permit(:quantity).merge(sku: \"b\")", "quantity: 1") },
  "a request's names, merged with data" => ->(w) { page.(w, "params.permit(:quantity).merge(JSON.parse(params[:text].to_s))", "text: \"#{json.(w)}\"") },
  "a request's names, merged with data in place" => ->(w) { page.(w, "params.permit(:quantity).tap { |given| given.merge!(JSON.parse(params[:text].to_s)) }", "text: \"#{json.(w)}\"") },
  "a request's names, with defaults of data" => ->(w) { page.(w, "params.permit(:quantity).with_defaults(JSON.parse(params[:text].to_s))", "text: \"#{json.(w)}\"") },
  "a request's names, and a key written by a name" => ->(w) { page.(w, "params.permit(:quantity).tap { |given| given[params[:text].to_s] = 1 }", "text: \"#{w}\"") },
  "a request's names, each given another name" => ->(w) { page.(w, "params.permit(:quantity).transform_keys { |_| params[:text].to_s }", "quantity: 1, text: \"#{w}\"") },
  "a request's names, merged with data in a local" => ->(w) { page.(w, "given", "text: \"#{json.(w)}\"", "    given = params.permit(:quantity)\n    given = given.merge(JSON.parse(params[:text].to_s))\n") },
  "names below a key, from data" => ->(w) { page.(w, "params.permit(one: params[:text].to_s.split(\",\"))[:one]", "one: { \"#{w}\" => 1 }, text: \"#{w}\"") },
  "an object of a module of the app" => ->(w) { service.(w, "one.is_a?(Fill#{w}) ? one.tap { one.assign_attributes(#{data}) } : one", "#{w.capitalize}use.new.odd(#{w.capitalize}.new, \"#{json.(w)}\")", parameters: "one, text").then { |files, value| [files.merge(w => record.(w, "  include Fill#{w}\n"), "fill#{w}" => "module Fill#{w}\nend\n"), value] } },
  "an object of a module of Active Model" => ->(w) { service.(w, "one.is_a?(ActiveModel::AttributeAssignment) ? one.tap { one.assign_attributes(#{data}) } : one", "#{w.capitalize}use.new.odd(#{w.capitalize}.new, \"#{json.(w)}\")", parameters: "one, text") },
  "an object of a module of Active Record" => ->(w) { service.(w, "one.is_a?(ActiveRecord::Persistence) ? one.tap { one.update(#{data}) } : one", "#{w.capitalize}use.new.odd(#{w.capitalize}.new, \"#{json.(w)}\")", parameters: "one, text") },
  "an object by a pattern of a module" => ->(w) { service.(w, "(case one\n  in ActiveModel::AttributeAssignment => two then two.tap { two.assign_attributes(#{data}) }\n  end)", "#{w.capitalize}use.new.odd(#{w.capitalize}.new, \"#{json.(w)}\")", parameters: "one, text") },
  "a relation of any class" => ->(w) { service.(w, "rows.is_a?(ActiveRecord::Relation) ? rows.new(#{data}) : nil", "#{w.capitalize}use.new.odd(#{w.capitalize}.all, \"#{json.(w)}\")", parameters: "rows, text") },
  "a merge into a relation of any class" => ->(w) { service.(w, "rows.is_a?(ActiveRecord::Relation) ? rows.merge({ create_with: #{data} }).new : nil", "#{w.capitalize}use.new.odd(#{w.capitalize}.all, \"#{json.(w)}\")", parameters: "rows, text") },
  "a class known to have the class methods of a module" => ->(w) { service.(w, "kind.is_a?(ActiveRecord::Persistence::ClassMethods) ? kind.create(#{data}) : nil", parameters: "kind, text") },
  "a send of merge" => ->(w) { [{ w => record.(w, "  def self.odd(text) = all.public_send(:merge, JSON.parse(text.to_s).deep_symbolize_keys).new\n") }, "#{w.capitalize}.odd(\"{\\\"create_with\\\":#{json.(w)}}\").#{w}"] },
  "a method object of merge" => ->(w) { [{ w => record.(w, "  def self.odd(text) = [JSON.parse(text.to_s).deep_symbolize_keys].map(&all.method(:merge)).first.new\n") }, "#{w.capitalize}.odd(\"{\\\"create_with\\\":#{json.(w)}}\").#{w}"] },
  "a send of with_options" => ->(w) { [{ w => record.(w, "  def self.odd(text) = public_send(:with_options, #{data}.symbolize_keys) { |one| one.new }\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "a merge of a hash with a hash of data in it" => ->(w) { [{ w => record.(w, "  def self.odd(text) = all.merge({ create_with: #{data} }).new\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] },
  "text that ERB runs" => ->(w) { [{ w => record.(w, "  def self.odd = ERB.new(\"<% @made = new(#{w}: 1) %>\").result(binding) && @made\n") }, "#{w.capitalize}.odd.#{w}"] },
  "text that a send runs" => ->(w) { [{ w => record.(w, "  def self.odd = send(:eval, \"new(#{w}: 1)\")\n") }, "#{w.capitalize}.odd.#{w}"] },
  "text that Ruby compiles" => ->(w) { [{ w => record.(w, "  def self.odd = RubyVM::InstructionSequence.compile(\"#{w.capitalize}.new(#{w}: 1)\").eval\n") }, "#{w.capitalize}.odd.#{w}"] },
  "text in a constant that runs" => ->(w) { [{ w => record.(w, "  MAKE = \"new(#{w}: 1)\"\n  def self.odd = class_eval(MAKE)\n") }, "#{w.capitalize}.odd.#{w}"] },
  "a value that a list of written calls hands on" => ->(w) { [{ w => record.(w, "  def self.odd(text) = #{data}.then { |row| new(quantity: 1, **row.symbolize_keys) }\n") }, "#{w.capitalize}.odd(\"#{json.(w)}\").#{w}"] }
}.freeze
ONLY = ENV["ONLY"]&.split(",")
WORDS = FORMS.keys.each_index.map { |at| "wy#{("a".ord + at / 26).chr}#{("a".ord + at % 26).chr}" }.freeze
MADE = FORMS.values.zip(WORDS).map { |form, word| form.call(word) }.freeze
PICKED = FORMS.keys.zip(WORDS, MADE).select { |_, word, _| ONLY.nil? || ONLY.include?(word) }.freeze
FILES = PICKED.map(&:last).flat_map { |files, *| files.map { |name, text| ["app/#{name.end_with?("controller") ? "controllers" : "models"}/#{name}.rb", text] } }.to_h.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FILES }.freeze
CASES = PICKED.map { |name, word, (_, value, target)| [name, nil, ENV["VALUES"] ? value : (name.start_with?("right") ? "\"a\"" : "1"), target || "#{word.capitalize}##{word}"] }.freeze
