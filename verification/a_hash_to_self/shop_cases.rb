# frozen_string_literal: true

# A method of a class hands a hash of unknown keys to `create` on self, and self is a relation of the model that holds the writer.
# [name, nil, run-time value, target]
MADE = ->(word) { "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\nend\n" }
FORMS = {
  "kra" => ["a method of a plain class (keeps its type)", { "app/models/kra_use.rb" => "class KraUse\n  def initialize(**given) = @given = given\n  def self.make(text) = new(**JSON.parse(text.to_s, symbolize_names: true))\nend\n" }],
  "krb" => ["ActiveRecord::Relation, opened", { "config/initializers/krb.rb" => "class ActiveRecord::Relation\n  def make_all(text) = build(JSON.parse(text.to_s))\nend\n" }],
  "krc" => ["ActiveRecord::Relation, opened in its module", { "lib/krc.rb" => "module ActiveRecord\n  class Relation\n    def make_all(text) = build(JSON.parse(text.to_s))\n  end\nend\n", "config/initializers/krc.rb" => "require Rails.root.join(\"lib/krc\").to_s\n" }]
}.freeze
PICKED = FORMS.slice(*ENV.fetch("ONLY", "kra").split(",")).freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => PICKED.reduce({}) { |files, (word, (_, others))| files.merge({ "app/models/#{word}.rb" => MADE.(word) }, others) } }.freeze
CASES = PICKED.map { |word, (name, *)| [name, nil, word == "kra" ? "\"a\"" : "1", "#{word.capitalize}##{word}"] }.freeze
