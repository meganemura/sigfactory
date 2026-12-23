SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  KIND = Class.new do\n    include MoneyHelper\n    attr_accessor :tag\n  end\n  def self.show = KIND.new.tap { |k| k.tag = TagKit.new }.el\nend\n"} }.freeze
RUN = "Card.show"
CASES = [["o4_class_new_attr el", nil, "7", "MoneyHelper#el"]].freeze
