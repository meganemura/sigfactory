SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/card.rb" => "class Card\n  include MoneyHelper\n  extend Forwardable\n  def_delegator :kit, :itself, :tag\n  def kit = TagKit.new\nend\n"} }.freeze
RUN = "Card.new.el"
CASES = [["n23_forwardable el", nil, "7", "MoneyHelper#el"]].freeze
