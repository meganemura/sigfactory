SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/base_card.rb" => "class BaseCard\n  def tag(*) = TagKit.new\nend\n", "app/models/card.rb" => "class Card\n  def self.show\n    BaseCard.class_eval { include MoneyHelper }\n    BaseCard.new.el\n  end\nend\n"} }.freeze
RUN = "Card.show"
CASES = [["o9_class_eval el", nil, "7", "MoneyHelper#el"]].freeze
