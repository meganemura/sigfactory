SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  def self.show\n    kind = Class.new do\n      include MoneyHelper\n      attr_accessor :tag\n    end\n    kind.new.tap { |k| k.tag = TagKit.new }.el\n  end\nend\n"} }.freeze
RUN = "Card.show"
CASES = [["q5_new_attr el", nil, "7", "MoneyHelper#el"]].freeze
