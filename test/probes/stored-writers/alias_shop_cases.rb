# frozen_string_literal: true

# A second name of a class takes a hash of any key, so the call on it opens
# the writers of the class itself.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/models/kw_real.rb" => "class KwReal < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :kwreal\n  def self.kept = new.tap { _1.kwreal = \"a\" }\nend\n",
  "lib/kw_alias.rb" => "KwAlias = KwReal\nclass KwAliasUse\n  def self.make(text) = KwAlias.new(JSON.parse(text))\nend\n"
} }.freeze
CASES = [["KW6 another name of the class", nil, "1", "KwReal#kwreal"]].freeze
