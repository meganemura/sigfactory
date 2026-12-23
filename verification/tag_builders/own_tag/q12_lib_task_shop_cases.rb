SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "lib/tasks/kind.rb" => "class LooseCard\n  include MoneyHelper\n  def tag(*) = TagKit.new\nend\n"} }.freeze
RUN = "(load \"lib/tasks/kind.rb\"; LooseCard.new.el)"
CASES = [["q12_lib_task el", nil, "7", "MoneyHelper#el"]].freeze
