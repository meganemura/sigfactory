# [name, source, run-time value, target]: the type written for the target must hold the value.
# Code gives a helper module to an object of the app, whose class answers
# content_tag itself.
SHOP = {
  "write" => {
    "app/models/card.rb" => "class Card\n  def content_tag(*) = 7\n  def show = extend(MoneyHelper).note\nend\n",
    "app/helpers/money_helper.rb" => <<~RUBY
      module MoneyHelper
        def amount(cents) = format("%d cents", cents)
        def note = content_tag(:p, "Paid")
        def two = 2
      end
    RUBY
  }
}.freeze
CASES = [
  ["content_tag", nil, "7", "MoneyHelper#note"],
  ["a control", nil, "2", "MoneyHelper#two"]
]
