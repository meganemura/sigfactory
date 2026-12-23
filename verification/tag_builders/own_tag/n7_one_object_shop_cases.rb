SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  def self.show\n    o = Object.new\n    def o.tag(*) = TagKit.new\n    o.extend(MoneyHelper).el\n  end\nend\n"} }.freeze
RUN = "Card.show"
CASES = [["n7_one_object el", nil, "7", "MoneyHelper#el"]].freeze
