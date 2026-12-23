SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/base_card.rb" => "class BaseCard\nend\n", "app/models/card.rb" => "class Card\n  def self.show\n    BaseCard.class_eval do\n      include MoneyHelper\n      def tag(*) = TagKit.new\n    end\n    BaseCard.new.el\n  end\nend\n"} }.freeze
RUN = "Card.show"
CASES = [["q7_class_eval_all el", nil, "7", "MoneyHelper#el"]].freeze
