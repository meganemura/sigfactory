# frozen_string_literal: true

# Each writer of a column, given each class that the signature takes, and what the reader gives after. Then right and wrong uses for check.
table = "ActiveRecord::Schema.verbose = false\nclass Zthing < ApplicationRecord\n  attribute :odd, :date\n  attribute :clock2, :time\n  attribute :ratio2, :float\n  attribute :cost2, :decimal\nend\n"
vals = { "date" => "Date.today", "time" => "Time.now", "zoned" => "Time.current", "datetime" => "DateTime.now", "utc" => "Time.now.utc", "far" => "Time.at(1 << 40)", "neg" => "Date.new(-4713, 1, 2)" }
nums = { "float" => "1.5", "nan" => "Float::NAN", "inf" => "-Float::INFINITY", "int" => "3", "big" => "BigDecimal(\"1.25\")", "bignan" => "BigDecimal(\"NaN\")", "biginf" => "BigDecimal(\"Infinity\")", "huge" => "1e300", "tiny" => "5e-324", "hugeint" => "10**400" }
cols = { "day" => vals, "at" => vals, "clock" => vals, "odd" => vals, "clock2" => vals, "cost" => nums, "whole" => nums, "ratio" => nums, "ratio2" => nums, "cost2" => nums, "wide" => nums }
ways = {
  "new" => ->(c, v) { "Zthing.new(#{c}: #{v}).#{c}" },
  "writer" => ->(c, v) { "Zthing.new.tap { |one| one.#{c} = #{v} }.#{c}" },
  "create" => ->(c, v) { "Zthing.create!(#{c}: #{v}).reload.#{c}" },
  "update_columns" => ->(c, v) { "Zthing.create!.tap { |one| one.update_columns(#{c}: #{v}) }.#{c}" },
  "where_new" => ->(c, v) { "Zthing.where(#{c}: #{v}).new.#{c}" },
  "find_or" => ->(c, v) { "Zthing.find_or_create_by!(#{c}: #{v}).#{c}" },
  "was" => ->(c, v) { "Zthing.new(#{c}: #{v}).tap { |one| one.#{c} = nil }.#{c}_was" },
  "change" => ->(c, v) { "Zthing.new(#{c}: #{v}).#{c}_change" },
  "pick" => ->(c, v) { "Zthing.create!(#{c}: #{v}).then { |one| Zthing.where(id: one.id).pick(:#{c}) }" }
}
groups = ways.map do |way, make|
  defs = cols.flat_map { |c, all| all.map { |n, v| next if c == "odd" && %w[create update_columns find_or where_new pick].include?(way) || c.end_with?("2") && %w[create update_columns find_or where_new pick].include?(way); "  def #{c}_#{n} = #{make.(c, v)}\n" } }.compact.join
  ["way #{way}", { "app/models/zthing.rb" => table.sub(/.*\n/, ""), "app/models/zuse.rb" => "class Zuse\n#{defs}end\n" }, "Zuse"]
end
groups
