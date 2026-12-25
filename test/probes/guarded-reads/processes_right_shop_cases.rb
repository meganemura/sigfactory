# frozen_string_literal: true

# A before_action keeps an action from a nil, and every process gives the
# controller the same callbacks: the parameter that the action hands @item to
# has a type without nil.
made = lambda do |name, top|
  ["app/controllers/#{name}_controller.rb", "class #{name.capitalize}Controller < ActionController::Base\n#{top.gsub(/^(?=.)/, "  ")}\n  def act_#{name}\n    item_of_#{name}(@item)\n    head :ok unless performed?\n  end\n\n  private\n\n  def set_item = @item = params[:id] == \"1\" ? 7 : nil\n  def require_item\n    head :not_found unless @item\n  end\n  def item_of_#{name}(item) = ($item = item)\nend\n"]
end

SHOP = {
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]],
  "write" => [
    made.("settled", "before_action :set_item, :require_item\n"),
    made.("plain", "PLAIN = %i[index]\nbefore_action :set_item\nbefore_action :require_item, except: PLAIN\n")
  ].to_h
}.freeze

ask = ->(name) { "$item = :unset; #{name.capitalize}Controller.action(:act_#{name}).call(Rack::MockRequest.env_for(\"/?id=1\")); $item" }

CASES = [
  ["right: every process has the guard", ask.("settled"), "7", "SettledController#item_of_settled(item)"],
  ["right: a list that nothing changes", ask.("plain"), "7", "PlainController#item_of_plain(item)"]
].freeze
