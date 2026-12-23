SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  extend self\n  def self.tag(*) = TagKit.new\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n"} }.freeze
RUN = "MoneyHelper.el"
CASES = [["n12_extend_self el", nil, "7", "MoneyHelper#el"]].freeze
