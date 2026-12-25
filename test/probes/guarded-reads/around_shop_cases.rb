# frozen_string_literal: true

# An around callback can run an action again, behind the guard that kept a nil
# away the first time. Each controller hands @item to a method of its own, and
# the type of that parameter must hold what it gets.
made = lambda do |name, around, action: "@item = nil\n    raise \"again\" unless @again", top: "", ahead: false|
  callbacks = ["before_action :set_item, :require_item", "around_action :try_again"]
  callbacks.reverse! if ahead
  ["app/controllers/#{name}_controller.rb", "class #{name.capitalize}Controller < ActionController::Base\n  #{callbacks.join("\n  ")}\n#{top.gsub(/^(?=.)/, "  ")}\n  def act_#{name}\n    item_of_#{name}(@item)\n    #{action}\n    head :ok unless performed?\n  end\n\n  private\n\n  def set_item = @item = params[:id] == \"1\" ? 7 : nil\n  def require_item\n    head :not_found unless @item\n  end\n  def try_again\n    #{around}\n  end\n  def item_of_#{name}(item) = ($items << item)\nend\n"]
end
retried = "yield\n  rescue RuntimeError\n    @again = true\n    retry"

SHOP = {
  "write" => [
    made.("once", "yield"),
    made.("kept", retried, action: "raise \"again\" unless @again"),
    made.("early", "return yield if params[:id] == \"1\"\n    yield"),
    made.("fresh", retried, ahead: true),
    made.("retried", retried),
    made.("second", "yield\n  rescue RuntimeError\n    @again = true\n    yield"),
    made.("looped", "2.times { yield }", action: "@item = nil"),
    made.("whiled", "tries = 0\n    while (tries += 1) < 3\n      yield\n    end", action: "@item = nil"),
    made.("twice", "yield\n    return yield if params[:id]", action: "@item = nil"),
    made.("handed", "again_and_again { yield }", action: "@item = nil", top: "def again_and_again\n  yield\n  yield\nend\n"),
    made.("helped", "yield\n    yield", action: "clear_item", top: "def clear_item = @item = nil\n")
  ].to_h
}.freeze

ask = ->(name) { "$items = []; (#{name.capitalize}Controller.action(:act_#{name}).call(Rack::MockRequest.env_for(\"/?id=1\")) rescue $error = $!); $items.last" }

CASES = [
  ["right: a yield runs the action once", ask.("once"), "7", "OnceController#item_of_once(item)"],
  ["right: the action leaves the variable alone", ask.("kept"), "7", "KeptController#item_of_kept(item)"],
  ["right: the first of two yields returns", ask.("early"), "7", "EarlyController#item_of_early(item)"],
  ["an around callback ahead of the guard", ask.("fresh"), "7", "FreshController#item_of_fresh(item)"],
  ["a retry", ask.("retried"), "nil", "RetriedController#item_of_retried(item)"],
  ["a second yield after an error", ask.("second"), "nil", "SecondController#item_of_second(item)"],
  ["a yield in a block that runs twice", ask.("looped"), "nil", "LoopedController#item_of_looped(item)"],
  ["a yield in a loop", ask.("whiled"), "nil", "WhiledController#item_of_whiled(item)"],
  ["a yield that returns after another", ask.("twice"), "nil", "TwiceController#item_of_twice(item)"],
  ["a yield in the block of a method of the app", ask.("handed"), "nil", "HandedController#item_of_handed(item)"],
  ["an action that clears it through a method", ask.("helped"), "nil", "HelpedController#item_of_helped(item)"]
].freeze
