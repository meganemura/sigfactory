# frozen_string_literal: true

# The same classes, defined in a file that the boot loads and the check does not read.
one = ->(name, path, text, a, b, moves) { [name, { "app/services/qq.rb" => "class Qq\n  def zmade = [#{a}, #{b}].last\n#{moves.each_with_index.map { |m, n| "  def zm#{n} = zmade.#{m}\n" }.join}end\n", path => text }, "Qq"] }
[
  one["change, in an initializer", "config/initializers/zday.rb", "class Zday < Date\n  def change(options) = 1\nend\n", "Date.today", "Zday.today", %w[beginning_of_month next_week]],
  one["since, in an initializer", "config/initializers/zstamp.rb", "class Zstamp < Time\n  def since(n) = 1\nend\n", "Time.now", "Zstamp.now", %w[next_week tomorrow end_of_month]],
  one["advance, in lib/", "lib/zday.rb", "class Zday < Date\n  def advance(options) = 1\nend\n", "Date.today", "(require Rails.root.join(\"lib/zday\"); Zday.today)", %w[tomorrow]]
]
