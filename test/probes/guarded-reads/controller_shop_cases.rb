# frozen_string_literal: true

# A before_action keeps an action from a nil. Each controller hands @item to a
# method of its own, and the type of that parameter must hold what it gets.
guard = "  before_action :load_item\n"
load = "  def load_item\n    @item = params[:id] == \"1\" ? 7 : nil\n    head :not_found unless @item\n  end\n  def drop_item = @item = nil\n  def item_of(item) = ($item = item)\n"
made = lambda do |name, show, more: "", top: guard, hidden: "", rest: "", kind: "ActionController::Base"|
  ["app/controllers/#{name}_controller.rb", "class #{name.capitalize}Controller < #{kind}\n#{top}  def show\n#{show.lines.map { "    #{_1.chomp}\n" }.join}    item_of(@item)\n    head :ok\n  end\n#{more}  private\n#{load}#{hidden}end\n#{rest}"]
end

SHOP = {
  "write" => {
    "app/models/item_runner.rb" => "class ItemRunner\n  def run(page) = page.preview\n  def self.ready = DirectController.new\nend\n",
    "app/models/item_board.rb" => "class ItemBoard\n  def initialize(page) = @page = page\n  def clear = @page.empty_item\n  def quiet = nil\nend\n",
    "app/helpers/item_marks_helper.rb" => "module ItemMarksHelper\n  def item_mark = controller.send(:forget_item).to_s\nend\n",
    **[
      made.("plain", "logger.info(\"x\")"),
      made.("emptied", "drop_item"),
      made.("handed", "@board.clear", top: "#{guard}  before_action { @board = ItemBoard.new(self) }\n", more: "  def empty_item = @item = nil\n"),
      made.("stored", "@board.clear", top: "  before_action :make_board, :load_item\n", more: "  def empty_item = @item = nil\n", hidden: "  def make_board = @board = ItemBoard.new(self)\n"),
      made.("rendered", "render_to_string(inline: \"<%= forget_item %>\")", top: "#{guard}  helper_method :forget_item\n", hidden: "  def forget_item = drop_item\n"),
      made.("skipped", "nil", rest: "class SkippedsController < SkippedController\n  skip_before_action :load_item\nend\n"),
      made.("onlied", "nil", top: "  before_action :load_item, only: :index\n", more: "  def index = head(:ok)\n"),
      made.("asked", "nil", top: "  before_action :load_item, if: -> { params[:ask] }\n"),
      made.("late", "nil", top: "#{guard}  before_action :drop_item\n"),
      made.("around", "nil", top: "#{guard}  around_action :wrap\n", hidden: "  def wrap\n    drop_item\n    yield\n  end\n"),
      made.("under", "nil", rest: "class UndersController < UnderController\n  before_action :drop_item\nend\n"),
      made.("replaced", "nil", rest: "class ReplacedsController < ReplacedController\n  private def load_item = @item = nil\nend\n"),
      made.("called", "nil", more: "  def index\n    drop_item\n    show\n  end\n"),
      made.("rescued", "raise \"x\" if params[:boom]", top: "#{guard}  rescue_from StandardError, with: :saved\n", hidden: "  def saved(_error)\n    drop_item\n    item_of(@item)\n    head :ok\n  end\n"),
      made.("tested", "nil", more: "  def index\n    item_of(@item)\n    head :ok\n  end\n", top: "  before_action :load_item, only: :show\n"),
      made.("blocked", "@board.call", top: "#{guard}  before_action { @board = -> { drop_item } }\n"),
      made.("direct", "nil").map { _1.sub("def show", "def preview") },
      made.("optional", "nil", top: "  before_action { load_item unless params[:skip] }\n")
    ].to_h
  }
}.freeze

ask = ->(controller, query = "id=1", action = "show") { "$item = :unset; #{controller}.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\")); $item" }
CASES = [
  ["GS1 control: a guard", ask.("PlainController"), "7", "PlainController#item_of(item)"],
  ["GS2 a method of the controller empties it", ask.("EmptiedController"), "nil", "EmptiedController#item_of(item)"],
  ["GS3 an object that a block handed self to", ask.("HandedController"), "nil", "HandedController#item_of(item)"],
  ["GS4 an object that a callback handed self to", ask.("StoredController"), "nil", "StoredController#item_of(item)"],
  ["GS5 a page calls a helper method", ask.("RenderedController"), "nil", "RenderedController#item_of(item)"],
  ["GS6 a class below skips the callback", "SkippedController; #{ask.("SkippedsController")}", "nil", "SkippedController#item_of(item)"],
  ["GS7 the callback runs for another action", ask.("OnliedController"), "nil", "OnliedController#item_of(item)"],
  ["GS8 the callback has a condition", ask.("AskedController"), "nil", "AskedController#item_of(item)"],
  ["GS9 a callback after it empties", ask.("LateController"), "nil", "LateController#item_of(item)"],
  ["GS10 an around callback empties", ask.("AroundController"), "nil", "AroundController#item_of(item)"],
  ["GS11 a class below empties", "UnderController; #{ask.("UndersController")}", "nil", "UnderController#item_of(item)"],
  ["GS12 a class below replaces the callback", "ReplacedController; #{ask.("ReplacedsController")}", "nil", "ReplacedController#item_of(item)"],
  ["GS13 another action calls the action", ask.("CalledController", "id=1", "index"), "nil", "CalledController#item_of(item)"],
  ["GS14 a rescue_from", ask.("RescuedController", "id=1&boom=1"), "nil", "RescuedController#item_of(item)"],
  ["GS15 an action with no guard", ask.("TestedController", "id=1", "index"), "nil", "TestedController#item_of(item)"],
  ["GS16 a kept lambda", ask.("BlockedController"), "nil", "BlockedController#item_of(item)"],
  ["GS17 a block that may not load", ask.("OptionalController", "id=1&skip=1"), "nil", "OptionalController#item_of(item)"],
  ["GS18 other code runs an action with no callback", "$item = :unset; c = ItemRunner.ready; c.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\"))); c.set_response!(ActionDispatch::Response.new); ItemRunner.new.run(c); $item", "nil", "DirectController#item_of(item)"]
].freeze
