SHOP = { "write" => {"app/models/tag_kit.rb" => "class TagKit\n  def initialize(*) = nil\n  def div(*) = 7\n  def tag(*) = self\nend\n", "app/helpers/money_helper.rb" => "module MoneyHelper\n  def el = tag.div(\"Paid\")\n  def two = 2\nend\n", "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n"} }.freeze
RUN = "ApplicationController.new.view_context.el"
CASES = [["o0_control el", nil, "nil", "MoneyHelper#el"]].freeze
