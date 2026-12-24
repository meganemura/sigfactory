# frozen_string_literal: true

# A record takes a hash whose keys the text shows: only the attributes that it
# names are written by it. Each trap hands a record a key that the text of the
# call does not show, or shows somewhere else. The controls keep their type.
# [name, nil, run-time value, target]
RECORD = "  self.table_name = \"line_items\"\n"
KEPT = lambda do |name, word, more = ""|
  "class #{name} < ApplicationRecord\n#{RECORD}  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
SHOP = { "write" => {
  "app/models/kw_permit.rb" => KEPT.("KwPermit", "kwpermit"),
  "app/controllers/kw_permits_controller.rb" =>
    "class KwPermitsController < ActionController::Base\n  def create = KwPermit.new(kw_params.except(:id))\n\n  private\n\n  def kw_params\n    " \
    "row = params.require(:kw).permit(:id, :quantity)\n    row[:quantity] = 1\n    row\n  end\nend\n",
  "app/models/kw_local.rb" => KEPT.("KwLocal", "kwlocal", "  def self.make\n    row = { quantity: 1 }\n    row[:id] = 2\n    new(**row)\n  end\n"),
  "app/models/kw_other.rb" => KEPT.("KwOther", "kwother"),
  "lib/kw_other_use.rb" => "class KwOtherUse\n  def self.make(text) = KwLocal.where(\"quantity > ?\", text)\nend\n",
  "app/models/kw_key.rb" => KEPT.("KwKey", "kwkey", "  def self.make(name)\n    row = { quantity: 1 }\n    row[name] = 1\n    new(row)\n  end\n"),
  "app/models/kw_lent.rb" => KEPT.("KwLent", "kwlent", "  def self.make(name)\n    row = { quantity: 1 }\n    fill(row, name)\n    new(row)\n  end\n  def self.fill(row, name) = row[name] = 1\n"),
  "app/models/kw_real.rb" => KEPT.("KwReal", "kwreal"),
  "lib/kw_alias.rb" => "KwAlias = KwReal\nclass KwAliasUse\n  def self.make(text) = KwAlias.new(JSON.parse(text))\nend\n",
  "app/models/kw_sql.rb" => KEPT.("KwSql", "kwsql", "  def self.make\n    row = connection.exec_query(\"select 1 as kwsql\").first\n    new(row)\n  end\n"),
  "app/models/kw_low.rb" => KEPT.("KwLow", "kwlow", "  def self.make(text) = new(row(text))\n  def self.row(text) = JSON.parse(text)\n"),
  "app/models/kw_plain.rb" => "class KwPlain\n  attr_accessor :kwplain\n  def self.kept = new.tap { _1.kwplain = \"a\" }\nend\n"
} }.freeze
CASES = [
  ["KW1 control, permitted by name", nil, "\"a\"", "KwPermit#kwpermit"],
  ["KW2 control, a literal hash in a local", nil, "\"a\"", "KwLocal#kwlocal"],
  ["KW3 control, no call", nil, "\"a\"", "KwOther#kwother"],
  ["KW4 a key that a value gives", nil, "1", "KwKey#kwkey"],
  ["KW5 a method that adds a key", nil, "1", "KwLent#kwlent"],
  ["KW6 another name of the class", nil, "1", "KwReal#kwreal"],
  ["KW7 a column that a query names", nil, "1", "KwSql#kwsql"],
  ["KW8 the keys of data through a method", nil, "1", "KwLow#kwlow"],
  ["KW9 control, a plain class", nil, "\"a\"", "KwPlain#kwplain"]
].freeze
