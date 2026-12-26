# frozen_string_literal: true

# Ways of a hash into a record that leave no `new(hash)` to see: a relation that
# keeps the hash, and a text that runs as code. Each form opens the writers of
# its own class alone, so the forms and the two right ones share a shop.
# [name, nil, run-time value, target]
RECORD = lambda do |word, more = ""|
  "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
DATA_OF = "JSON.parse(text.to_s)"
FORMS = {
  "ksma" => ["right, a record", "", "\"a\""],
  "ksmb" => ["right, a record filled from names spelled out", "  def self.odd = new(quantity: 1)\n", "\"a\""],
  "ksmc" => ["where! keeps the hash", "  def self.odd(text) = all.tap { |rows| rows.where!(#{DATA_OF}) }.new\n", "1"],
  "ksmd" => ["create_with! keeps the hash", "  def self.odd(text) = all.tap { |rows| rows.create_with!(#{DATA_OF}) }.new\n", "1"],
  "ksme" => ["a merge of a hash into a relation", "  def self.odd(text) = all.merge(#{DATA_OF}.deep_symbolize_keys).new\n", "1"],
  "ksmg" => ["a merge of a hash with a hash of data in it", "  def self.odd(text) = all.merge({ create_with: #{DATA_OF} }).new\n", "1"],
  "ksmh" => ["a send of merge", "  def self.odd(text) = all.public_send(:merge, #{DATA_OF}.deep_symbolize_keys).new\n", "1"],
  "ksmf" => ["a text that runs spells the key", "  def self.odd = eval(\"new(ksmf: 1)\")\n", "1"]
}.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FORMS.to_h { |word, (_, more)| ["app/models/#{word}.rb", RECORD.(word, more)] } }.freeze
CASES = FORMS.map { |word, (name, _, value)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
