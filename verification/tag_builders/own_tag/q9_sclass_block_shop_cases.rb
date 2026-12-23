SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  def show\n    class << self\n      include MoneyHelper\n      def tag(*) = TagKit.new\n    end\n    el\n  end\nend\n"} }.freeze
RUN = "Card.new.show"
CASES = [["q9_sclass_block el", nil, "7", "MoneyHelper#el"]].freeze
