SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/helpers/odd_helper.rb" => "module OddHelper\n  def tag(*) = TagKit.new\nend\n"} }.freeze
RUN = "Class.new(ActionView::Base) { include MoneyHelper, OddHelper }.empty.el"
CASES = [["n6_other_helper el", nil, "7", "MoneyHelper#el"]].freeze
