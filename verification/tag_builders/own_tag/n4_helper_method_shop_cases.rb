SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/controllers/money_controller.rb" => "class MoneyController < ActionController::Base\n  helper MoneyHelper\n  helper_method :tag\n  def tag(*) = TagKit.new\nend\n"} }.freeze
RUN = "MoneyController.new.view_context.el"
CASES = [["n4_helper_method el", nil, "7", "MoneyHelper#el"]].freeze
