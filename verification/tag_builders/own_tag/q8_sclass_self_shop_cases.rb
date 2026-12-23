SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  def show\n    singleton_class.include(MoneyHelper)\n    el\n  end\n  def tag(*) = TagKit.new\nend\n"} }.freeze
RUN = "Card.new.show"
CASES = [["q8_sclass_self el", nil, "7", "MoneyHelper#el"]].freeze
