SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  include MoneyHelper\n  def method_missing(*) = TagKit.new\n  def respond_to_missing?(*) = true\nend\n"} }.freeze
RUN = "Card.new.el"
CASES = [["n9_missing el", nil, "7", "MoneyHelper#el"]].freeze
