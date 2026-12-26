# frozen_string_literal: true

# A class below Date or Time that answers a step of a move itself. Each move
# written for Date and Time may then run on it, wherever the class is
# written: a file of lib/ may be loaded after the boot.
FORMS = {
  "a class of the models answers a step" => ["Date", "beginning_of_quarter"],
  "a move of a time" => ["Time", "beginning_of_hour"],
  "a zoned time moved" => ["ActiveSupport::TimeWithZone", "next_year"]
}.freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h { |(_, (_, body)), at| ["app/models/below#{at}.rb", "class Below#{at}\n  def initialize(day) = @day = day\n  def value = [Date.today, Time.now, Time.current].fetch(#{at}).#{body}\nend\n"] }.merge(
    "app/models/day.rb" => "class Day < Date\n  def change(options) = \"day\"\nend\n"
  )
}.freeze
CASES = FORMS.each_with_index.map { |(name, _), at| [name, nil, "\"x\"", "Below#{at}#value"] }.freeze
