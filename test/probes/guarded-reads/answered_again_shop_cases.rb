# frozen_string_literal: true

# A callback stops a request by the response that it leaves, so one that
# takes the response back lets the request go on. It stands in an app of its
# own, since one such line leaves no guard of the app.
def_of = lambda do |name, calls, more = ""|
  ["app/controllers/#{name}_controller.rb", "class #{name.capitalize}Controller < ActionController::Base\n  before_action #{calls}\n  def show\n    item_of(@item)\n    head :ok\n  end\n  private\n  def item_of(item) = ($item = item)\n  def set_item = @item = params[:id] == \"1\" ? 7 : nil\n  def require_item\n    head :not_found unless @item\n  end\n#{more}end\n"]
end
SHOP = {
  "write" => [
    def_of.("reset", ":set_item, :require_reset", "  def require_reset\n    require_item\n    self.response_body = nil\n  end\n"),
    def_of.("named", ":set_item, :require_named", "  def require_named\n    require_item\n    instance_variable_set(:@_response_body, nil)\n  end\n"),
    def_of.("asked", ":set_item, :require_item", "  def performed? = false\n")
  ].to_h
}.freeze
ask = ->(controller) { "$item = :unset; (#{controller}.action(:show).call(Rack::MockRequest.env_for(\"/?id=2\")) rescue nil); $item" }
CASES = [
  ["the response is taken back", ask.("ResetController"), "nil", "ResetController#item_of(item)"],
  ["the response is taken back by its variable", ask.("NamedController"), "nil", "NamedController#item_of(item)"],
  ["the controller says that nothing was answered", ask.("AskedController"), "nil", "AskedController#item_of(item)"]
].freeze
