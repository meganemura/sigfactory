SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/controllers/money_controller.rb" => "class MoneyController < ActionController::Base\n  include MoneyHelper\n  def tag(*) = TagKit.new\nend\n"} }.freeze
RUN = "MoneyController.new.el"
CASES = [["n16_controller el", nil, "7", "MoneyHelper#el"]].freeze
