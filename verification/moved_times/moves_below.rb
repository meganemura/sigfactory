# frozen_string_literal: true

# A class below Time or Date that answers a step of a move, and a move of a value whose type is Time or Date.
one = ->(name, path, text, a, b, moves) { [name, { "app/services/qq.rb" => "class Qq\n  def zmade = [#{a}, #{b}].last\n#{moves.each_with_index.map { |m, n| "  def zm#{n} = zmade.#{m}\n" }.join}end\n", path => text }, "Qq"] }
[
  one["advance, in app/", "app/models/zday.rb", "class Zday < Date\n  def advance(options) = 1\nend\n", "Date.today", "Zday.today", %w[tomorrow days_ago(1) next_week last_month end_of_month]],
  one["change, in app/", "app/models/zday.rb", "class Zday < Date\n  def change(options) = 1\nend\n", "Date.today", "Zday.today", %w[beginning_of_month beginning_of_year next_week tomorrow]],
  one["since, below Time", "app/models/zstamp.rb", "class Zstamp < Time\n  def since(n) = 1\nend\n", "Time.now", "Zstamp.now", %w[next_week tomorrow ago(1) beginning_of_day end_of_month]],
  one["advance, in an initializer", "config/initializers/zday.rb", "class Zday < Date\n  def advance(options) = 1\nend\n", "Date.today", "Zday.today", %w[tomorrow]],
  one["plus, below Date", "app/models/zday.rb", "class Zday < Date\n  def +(n) = 1\nend\n", "Date.today", "Zday.today", %w[tomorrow next_week end_of_week]],
  one["wday, below Date", "app/models/zday.rb", "class Zday < Date\n  def acts_like?(x) = \"a\"\n  def days_since(n) = 1\nend\n", "Date.today", "Zday.today", %w[end_of_week end_of_month next_week]]
]
