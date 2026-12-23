SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/models/odd_tag.rb" => "module OddTag\n  def tag(*) = TagKit.new\nend\n", "app/models/card.rb" => "class Card\n  def show(view) = view.extend(OddTag).el\nend\n"} }.freeze
RUN = "Card.new.show(ActionController::Base.new.view_context.extend(MoneyHelper))"
CASES = [["n5_view_extend el", nil, "7", "MoneyHelper#el"]].freeze
