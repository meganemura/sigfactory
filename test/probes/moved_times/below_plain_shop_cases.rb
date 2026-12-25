# frozen_string_literal: true

require "date"

# A class below Date or Time that answers no move itself: each move of one
# gives a plain Date or Time.
FORMS = {
  "a class below Date" => ["Day.today.beginning_of_month", "Date.today"],
  "a class below Time" => ["Tick.now.beginning_of_month", "Time.now"],
  "a class below Date adds" => ["Day.today.tomorrow", "Date.today"]
}.freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h { |(_, (body, _)), at| ["app/models/moved#{at}.rb", "class Moved#{at}\n  def value = #{body}\nend\n"] }.merge(
    "app/models/day.rb" => "class Day < Date\nend\n", "app/models/tick.rb" => "class Tick < Time\nend\n"
  )
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Moved#{at}#value"] }.freeze
