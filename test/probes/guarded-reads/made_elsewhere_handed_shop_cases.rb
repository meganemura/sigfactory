# frozen_string_literal: true

# A before_action keeps an action from a nil, and a model makes the
# controller itself, from a class that a caller hands it, and calls the action
# by its name. No callback runs then. The type of the parameter that the
# action hands @item to must hold the nil.
made = lambda do |name|
  ["app/controllers/#{name}_controller.rb", "class #{name.capitalize}Controller < ActionController::Base\n  before_action :set_item, :require_item\n  def act_#{name}\n    item_of_#{name}(@item)\n    head :ok unless performed?\n  end\n\n  private\n\n  def set_item = @item = params[:id] == \"1\" ? 7 : nil\n  def require_item\n    head :not_found unless @item\n  end\n  def item_of_#{name}(item) = ($item = item)\nend\n"]
end
ready = "one.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\")))\n    one.set_response!(ActionDispatch::Response.new)"

SHOP = {
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]],
  "write" => [
    made.("settled"), made.("handed"),
    ["app/models/hander.rb", "class Hander\n  def open(kind) = ready(kind.new)\n\n  def ready(one)\n    #{ready}\n    one.act_handed\n  end\nend\n"]
  ].to_h
}.freeze

CASES = [
  ["right: only Rails runs the action", "$item = :unset; SettledController.action(:act_settled).call(Rack::MockRequest.env_for(\"/?id=1\")); $item", "7", "SettledController#item_of_settled(item)"],
  ["a model hands one on to a method that runs it", "$item = :unset; Hander.new.open(HandedController); $item", "nil", "HandedController#item_of_handed(item)"]
].freeze
