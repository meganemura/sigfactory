# frozen_string_literal: true

# A step that the moves stand on, replaced in the app, so each move gives
# what the step gives.
FORMS = {
  "a move of Date that ends in change" => "Date.today.beginning_of_month",
  "a move of Date that ends in advance" => "Date.today.tomorrow",
  "a zoned time added to" => "Time.current + 1.day",
  "a zoned time moved" => "Time.current.next_year"
}.freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h { |(_, body), at| ["app/models/moved#{at}.rb", "class Moved#{at}\n  def value\n    #{body}\n  end\nend\n"] }.merge(
    "config/initializers/moves.rb" => "class Date\n  def advance(options) = \"far\"\nend\nclass Time\n  def +(other) = \"sum\"\nend\n"
  )
}.freeze
CASES = FORMS.each_with_index.map { |(name, _), at| [name, nil, "\"x\"", "Moved#{at}#value"] }.freeze
