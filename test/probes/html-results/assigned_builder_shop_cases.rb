# [name, source, run-time value, target]: the type written for the target must hold the value.
# A view's assigns are written as instance variables, by their names without
# the @, so the app gives its own tag builder where no text writes the variable.
SHOP = {
  "write" => {
    "app/models/tag_kit.rb" => "class TagKit\n  def content_tag_string(*) = 7\n  def self.install(view) = view.assign(\"tag_builder\" => new)\nend\n",
    "app/helpers/money_helper.rb" => <<~RUBY
      module MoneyHelper
        def amount(cents) = format("%d cents", cents)
        def note = content_tag(:p, "Paid")
        def linked = link_to("Paid", "/")
        def two = 2
      end
    RUBY
  }
}.freeze
CASES = [
  ["content_tag", nil, "7", "MoneyHelper#note"],
  ["link_to, which calls content_tag", nil, "7", "MoneyHelper#linked"],
  ["a control", nil, "2", "MoneyHelper#two"]
]
