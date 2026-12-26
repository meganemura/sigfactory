# frozen_string_literal: true

# An app keeps the callback that lets a request go on in a concern, as
# `require_login`, or lets one such callback call another. Each controller
# hands @item to a method of its own, and the type of that parameter must hold
# what it gets.
gate = <<~RUBY
  module ItemGate
    extend ActiveSupport::Concern
    def set_item = @item = params[:id] == "1" ? 7 : nil
    def require_item
      if @item
        true
      else
        head :not_found
      end
    end
    def require_number
      require_item
      logger.info("a number")
    end
    def require_asked = (require_item if params[:ask])
    def require_none = [].each { require_item }
    def require_saved
      raise "x" if params[:id] != "1"
      require_item
    rescue StandardError
      nil
    end
    def require_either = params[:ask] || require_item
    def note_item = logger.info(@item.to_s)
    def drop_item = @item = nil
  end
RUBY
made = lambda do |name, calls, more = "", rest: ""|
  ["app/controllers/#{name}_controller.rb", "class #{name.capitalize}Controller < ActionController::Base\n  include ItemGate\n#{more.lines.grep(/include|prepend/).join}  before_action #{calls}\n  def show\n    item_of(@item)\n    head :ok\n  end\n#{more.lines.grep_v(/include|prepend/).join}  private def item_of(item) = ($item = item)\nend\n#{rest}"]
end
SHOP = {
  "write" => {
    "app/controllers/concerns/item_gate.rb" => gate,
    "app/controllers/concerns/open_gate.rb" => "module OpenGate\n  extend ActiveSupport::Concern\n  def require_item = nil\nend\n",
    "app/models/gate_opener.rb" => "class GateOpener\n  def self.open = ::LateController.define_method(:require_item) { nil }\nend\n",
    **[
      made.("gated", ":set_item, :require_item"),
      made.("numbered", ":set_item, :require_number"),
      made.("asked", ":set_item, :require_asked"),
      made.("empty", ":set_item, :require_none"),
      made.("saved", ":set_item, :require_saved"),
      made.("either", ":set_item, :require_either"),
      made.("noted", ":set_item, :note_item"),
      made.("dropped", ":set_item, :require_item, :drop_item"),
      made.("own", ":set_item, :require_item", "  private def require_item = nil\n"),
      made.("inner", ":set_item, :require_number", "  private def require_item = nil\n"),
      made.("opened", ":set_item, :require_item", "  include OpenGate\n"),
      made.("ahead", ":set_item, :require_number", "  prepend OpenGate\n"),
      made.("above", ":set_item, :require_number", rest: "class AbovesController < AboveController\n  private def require_item = nil\nend\n"),
      made.("late", ":set_item, :require_item"),
      made.("first", ":require_item, :set_item")
    ].to_h
  }
}.freeze
ask = ->(controller, query = "id=2") { "$item = :unset; #{controller}.action(:show).call(Rack::MockRequest.env_for(\"/?#{query}\")); $item" }
CASES = [
  ["right: a guard in a concern", ask.("GatedController", "id=1"), "7", "GatedController#item_of(item)"],
  ["right: a guard that calls another", ask.("NumberedController", "id=1"), "7", "NumberedController#item_of(item)"],
  ["it calls the guard on a condition", ask.("AskedController"), "nil", "AskedController#item_of(item)"],
  ["it calls the guard in a block", ask.("EmptyController"), "nil", "EmptyController#item_of(item)"],
  ["an error comes before the guard", ask.("SavedController"), "nil", "SavedController#item_of(item)"],
  ["the guard stands on one side of an or", ask.("EitherController", "id=2&ask=1"), "nil", "EitherController#item_of(item)"],
  ["a callback of the concern that lets each go on", ask.("NotedController"), "nil", "NotedController#item_of(item)"],
  ["a callback of the concern empties", ask.("DroppedController", "id=1"), "nil", "DroppedController#item_of(item)"],
  ["the controller has a method of its own", ask.("OwnController"), "nil", "OwnController#item_of(item)"],
  ["the controller has its own of the one that is called", ask.("InnerController"), "nil", "InnerController#item_of(item)"],
  ["another concern answers", ask.("OpenedController"), "nil", "OpenedController#item_of(item)"],
  ["another concern stands ahead", ask.("AheadController"), "nil", "AheadController#item_of(item)"],
  ["a class below has its own", "AboveController; #{ask.("AbovesController")}", "nil", "AboveController#item_of(item)"],
  ["other code takes the guard's place", "GateOpener.open; #{ask.("LateController")}", "nil", "LateController#item_of(item)"],
  ["the guard comes first", ask.("FirstController", "id=1"), "7", "FirstController#item_of(item)"]
].freeze
