# frozen_string_literal: true

# More ways by which a hash, or a value of another class, reaches an attribute writer of a record. Each form has a class of its own beside two right ones, so all share a shop. One such form takes the types of every writer in the shop, so each runs in a shop of its own beside the right ones: ONLY=zwaa,zwad.
RECORD = lambda do |word, more = ""|
  "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
DATA = "JSON.parse(text.to_s)"
FORMS = {
  "zwaa" => ["right, a record", "", "\"a\""],
  "zwab" => ["right, names spelled out", "  def self.odd = new(quantity: 1)\n", "\"a\""],
  "zwac" => ["insert_all is no writer (right)", "  def self.odd = insert_all([{ quantity: 1 }])\n", "\"a\""],
  "zwad" => ["a list of hashes", "  def self.odd(text) = create(#{DATA})\n", "1"],
  "zwae" => ["build on a relation", "  def self.odd(text) = where(quantity: 1).build(#{DATA})\n", "1"],
  "zwaf" => ["find_or_initialize_by", "  def self.odd(text) = find_or_initialize_by({ quantity: 1 }, &->(r) { r.assign_attributes(#{DATA}) })\n", "1"],
  "zwag" => ["attributes= of each pair", "  def self.odd(text) = new.tap { |r| #{DATA}.each { |k, v| r[k] = v rescue r.public_send(\"\#{k}=\", v) } }\n", "1"],
  "zwah" => ["a method object", "  def self.odd(text) = #{DATA}.then(&method(:new))\n", "1"],
  "zwai" => ["update of a class", "  def self.odd(text) = update(1, #{DATA})\n", "1"],
  "zwaj" => ["a splat of keywords", "  def self.odd(text) = new(**#{DATA}.symbolize_keys)\n", "1"],
  "zwak" => ["a hash that is filled", "  def self.odd(text) = new({}.tap { |h| h[text.to_s] = 1 })\n", "1"],
  "zwal" => ["scoping", "  def self.odd(text) = create_with(#{DATA}).scoping { new }\n", "1"],
  "zwam" => ["a default scope", "  def self.odd(text) = unscoped.create_with(#{DATA}).first_or_initialize\n", "1"],
  "zwan" => ["from_json", "  include ActiveModel::Serializers::JSON\n  def attributes=(h)\n    h.each { |k, v| public_send(\"\#{k}=\", v) }\n  end\n  def self.odd(text) = new.from_json(text)\n", "1"],
  "zwao" => ["with_options", "  def self.odd(text) = with_options(#{DATA}.symbolize_keys) { |o| o.new({}) }\n", "1"],
  "zwap" => ["instance_exec", "  def self.odd(text) = new.tap { |r| r.instance_exec(#{DATA}) { |h| assign_attributes(h) } }\n", "1"],
  "zwaq" => ["dup with a change", "  def self.odd(text) = kept.dup.tap { |r| r.zwaq = text.to_i }\n", "1"],
  "zwar" => ["multiple targets", "  def self.odd(text) = new.tap { |r| r.zwar, x = text.to_i, 1 }\n", "1"],
  "zwas" => ["an or-write", "  def self.odd(text) = new.tap { |r| r.zwas ||= text.to_i }\n", "1"],
  "zwat" => ["a for loop", "  def self.odd(text)\n    r = new\n    for r.zwat in [text.to_i] do 1 end\n    r\n  end\n", "1"],
  "zwau" => ["a rescue into it", "  def self.odd(text)\n    r = new\n    begin; raise text.to_s; rescue => r.zwau; end\n    r\n  end\n", "RuntimeError.new(\"x\")"],
  "zwav" => ["an operator", "  def self.odd(text) = kept.tap { |r| r.zwav = \"\"; r.zwav += text.to_s; r.zwav &&= 1 }\n", "1"],
  "zwaw" => ["a block parameter", "  def self.odd(text) = new.tap { |r| [[r, text.to_i]].each { |a, b| a.zwaw = b } }\n", "1"]
}.select { |word, _| ENV.fetch("ONLY", word).include?(word) }.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FORMS.to_h { |word, (_, more)| ["app/models/#{word}.rb", RECORD.(word, more)] } }.freeze
CASES = FORMS.map { |word, (name, _, value)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
