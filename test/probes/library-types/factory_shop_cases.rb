# The factory of an Arel class may be replaced, so arel_table and arel have
# no type. The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/table_probe.rb" => "class TableProbe < ApplicationRecord\n  self.table_name = \"orders\"\n\n  module Made\n    def new(*, **) = 7\n  end\n\n  def self.swap = [Arel::Table, Arel::SelectManager].each { _1.singleton_class.prepend(Made) }\n\n  def self.table\n    swap\n    arel_table\n  end\n\n  def self.built\n    swap\n    all.arel\n  end\nend\n"
  }
}.freeze
CASES = [
  ["arel_table after the app replaces the factory of its class", nil, "7", "TableProbe.table"],
  ["arel after the app replaces the factory of its class", nil, "7", "TableProbe.built"]
].freeze
