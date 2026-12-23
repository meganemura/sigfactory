SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  KIND = Class.new do\n    include MoneyHelper\n    def tag(*) = TagKit.new\n  end\n  def self.show = KIND.new.el\nend\n"} }.freeze
RUN = "Card.show"
CASES = [["o3_class_new_block el", nil, "7", "MoneyHelper#el"]].freeze
