# frozen_string_literal: true

# A class method of a concern, or of a class above, and a macro of the record
# that makes one of the same name on the class itself, which Ruby finds first.
# The run-time value stands for the relation or the Hash that the macro gives.
# [name, nil, run-time value, target]
CONCERNS = {
  "scope beside a concern" => ["zscoped", "scope :zscoped, -> { where(id: 1) }", ":relation"],
  "enum beside a concern" => ["zka", "enum :name, { zka: \"a\", zkb: \"b\" }", ":relation"],
  "the values of an enum beside a concern" => ["names", "enum :name, { zla: \"a\", zlb: \"b\" }", ":hash"],
  "no macro of the name (right)" => ["zplain", "scope :zother, -> { where(id: 1) }", "7"]
}.freeze
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => CONCERNS.values.each_with_index.with_object({}) do |((name, line, _), at), files|
    files["app/models/concerns/named#{at}.rb"] = "module Named#{at}\n  extend ActiveSupport::Concern\n  class_methods do\n    def #{name}(*) = 7\n  end\nend\n"
    files["app/models/marked#{at}.rb"] = "class Marked#{at} < ApplicationRecord\n  self.table_name = \"customers\"\n  include Named#{at}\n  #{line}\nend\n"
    files["app/models/asker#{at}.rb"] = "class Asker#{at}\n  def ask = Marked#{at}.#{name}\nend\n"
  end.merge(
    "app/models/marked_above.rb" => "class MarkedAbove < ApplicationRecord\n  self.abstract_class = true\n  def self.zlow(*) = 7\nend\n",
    "app/models/marked_below.rb" => "class MarkedBelow < MarkedAbove\n  self.table_name = \"customers\"\n  scope :zlow, -> { where(id: 1) }\nend\n",
    "app/models/asker_below.rb" => "class AskerBelow\n  def ask = MarkedBelow.zlow\nend\n"
  )
}.freeze
CASES = [*CONCERNS.each_with_index.map { |(name, (_, _, value)), at| [name, nil, value, "Asker#{at}#ask"] }, ["scope below a class that has the name", nil, ":relation", "AskerBelow#ask"]].freeze
