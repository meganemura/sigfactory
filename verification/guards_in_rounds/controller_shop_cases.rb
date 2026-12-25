# frozen_string_literal: true

# A callback stops the request unless @item holds a value, and the action hands @item to a method of its own. Each form lets the action
# run with no value in a way that the callbacks of the booted app do not show. PART picks the forms that share a shop; the ones that
# change what every controller answers stand alone (ONLY).
made = lambda do |name, more = "", calls: ":set_NAME, :require_NAME", action: "act_#{name}", rest: "", gate: "head :not_found unless @item", body: "item_of_NAME(@item)\n    head :ok unless performed?"|
  text = "class #{name.capitalize}Controller < ActionController::Base\n  before_action #{calls}\n#{more.gsub(/^(?=.)/, "  ")}\n  def #{action}\n    #{body}\n  end\n\n  private\n\n" \
         "  def set_NAME = @item = params[:id] == \"1\" ? 7 : nil\n  def require_NAME\n    #{gate}\n  end\n  def item_of_NAME(item) = ($item = item)\nend\n#{rest}"
  { "app/controllers/#{name}_controller.rb" => text.gsub("NAME", name) }
end
ask = ->(name, action: "act_#{name}", query: "id=2", first: "") { "$item = :unset; #{first}(#{name.capitalize}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\")) rescue $error = $!); $item" }
ROWS = {
  "plain" => [made.("plain"), ask.("plain", query: "id=1"), "7"],
  # The action runs by another name or another way.
  "aliased" => [made.("aliased", calls: ":set_NAME, :require_NAME, only: :act_NAME").transform_values { _1.sub("\n  private\n", "  alias_method :other_aliased, :act_aliased\n\n  private\n") }, ask.("aliased", action: "other_aliased"), "nil"],
  "keyword" => [made.("keyword", calls: ":require_NAME, only: :act_NAME").transform_values { _1.sub("\n  private\n", "  alias other_keyword act_keyword\n\n  private\n") }, ask.("keyword", action: "other_keyword"), "nil"],
  "rescued" => [made.("rescued", "rescue_from ArgumentError, with: :act_NAME\ndef fails = raise(ArgumentError)\n", calls: ":set_NAME, :require_NAME, only: :act_NAME"), ask.("rescued", action: "fails"), "nil"],
  "blocked" => [made.("blocked", "rescue_from(ArgumentError) { act_NAME }\ndef fails = raise(ArgumentError)\n", calls: ":set_NAME, :require_NAME, only: :act_NAME"), ask.("blocked", action: "fails"), "nil"],
  "after" => [made.("after", "after_action :act_NAME, only: :plain_one\ndef plain_one = head(:ok)\n", calls: ":set_NAME, :require_NAME, only: :act_NAME"), ask.("after", action: "plain_one"), "nil"],
  "before" => [made.("before", "before_action :act_NAME, only: :plain_two\ndef plain_two = head(:ok)\n", calls: ":set_NAME, :require_NAME, only: :act_NAME"), ask.("before", action: "plain_two"), "nil"],
  "copied" => [made.("copied", calls: ":set_NAME, :require_NAME, only: :act_NAME").transform_values { _1.sub("\n  private\n", "  define_method(:other_copied, instance_method(:act_copied))\n\n  private\n") }, ask.("copied", action: "other_copied"), "nil"],
  "called" => [made.("called", "def other_NAME = act_NAME\n", calls: ":set_NAME, :require_NAME, only: :act_NAME"), ask.("called", action: "other_called"), "nil"],
  "processed" => [made.("processed", "def process_action(*) = (act_NAME; super)\n"), ask.("processed"), "nil"],
  "missing" => [made.("missing", "def action_missing(*) = act_NAME\n"), ask.("missing", action: "nothing"), "nil"],
  # The callbacks change after the boot, or stand under a condition of the boot.
  "skipped" => [made.("skipped", "def self.open = skip_before_action(:require_NAME)\n"), ask.("skipped", first: "SkippedController.open; "), "nil"],
  "skipped_by" => [made.("lifted").merge("app/models/lifter.rb" => "class Lifter\n  def self.lift = LiftedController.skip_before_action(:require_lifted)\nend\n"), ask.("lifted", first: "Lifter.lift; "), "nil", "LiftedController"],
  "reset" => [made.("cleared", "def self.open = reset_callbacks(:process_action)\n"), ask.("cleared", first: "ClearedController.open; "), "nil", "ClearedController"],
  "below" => [made.("over").merge("app/models/under.rb" => "class Under\n  def self.made = Class.new(OverController) { skip_before_action :require_over }\nend\n"), "$item = :unset; Under.made.action(:act_over).call(Rack::MockRequest.env_for(\"/?id=2\")); $item", "nil", "OverController"],
  "environment" => [made.("placed", calls: ":set_NAME").transform_values { _1.sub("  def act_", "  before_action :require_placed unless ENV[\"OPEN\"]\n  def act_") }, "ENV[\"OPEN\"] = \"1\"; Object.send(:remove_const, :PlacedController); load(Rails.root.join(\"app/controllers/placed_controller.rb\")); #{ask.("placed")}", "nil", "PlacedController"],
  # A value lost between the callback and the read, and a read that runs again or later.
  "turns" => [made.("turns", body: "2.times { item_of_NAME(@item); lose }\n    head :ok").transform_values { _1.sub("  def item_of_", "  def lose = @item = nil\n  def item_of_") }, ask.("turns", query: "id=1"), "nil"],
  "ensured" => [made.("ensured", body: "lose\n  ensure\n    item_of_NAME(@item)\n    head :ok").transform_values { _1.sub("  def item_of_", "  def lose = @item = nil\n  def item_of_") }, ask.("ensured", query: "id=1"), "nil"],
  "given" => [made.("given", "define_method(:step_NAME) { lose }\nhide_action rescue nil\n", body: "step_given\n    item_of_NAME(@item)\n    head :ok").transform_values { _1.sub("hide_action rescue nil\n", "").sub("  def item_of", "  def lose = @item = nil\n  def item_of_") }, ask.("given", query: "id=1"), "nil"],
  # A callback that answers, and the request goes on.
  "fresh" => [made.("fresh", gate: "return if @item\n    response.reset! if head(:not_found)"), ask.("fresh"), "nil"],
  "caught" => [made.("caught", gate: "begin\n      raise \"x\" unless @item\n    rescue StandardError\n      logger.info(\"none\")\n    end"), ask.("caught"), "nil"],
  "formats" => [made.("formats", gate: "return if @item\n    respond_to { |format| format.json { head :not_found } ; format.any { logger.info(\"any\") } }"), ask.("formats"), "nil"],
  "basic" => [made.("basic", gate: "return if @item\n    authenticate_or_request_with_http_basic { true }"), ask.("basic"), "nil"],
  "text" => [made.("text", gate: "return if @item\n    render_to_string(plain: \"no\")"), ask.("text"), "nil"],
  "later" => [made.("later", gate: "return if @item\n    -> { head :not_found }"), ask.("later"), "nil"]
}.freeze
ALONE = {
  "streamed" => [made.("streamed", body: "self.response_body = Enumerator.new { |y| y << item_of_NAME(@item).to_s }").transform_values { _1.sub("  def item_of_", "  def lose = @item = nil\n  def item_of_").sub("  private\n", "  private\n\n  after_action :lose\n") }, "$item = :unset; StreamedController.action(:act_streamed).call(Rack::MockRequest.env_for(\"/?id=1\"))[2].each { }; $item", "nil"],
  "responded" => [made.("responded", gate: "head :not_found unless @item\n    self.response = ActionDispatch::Response.new"), ask.("responded"), "nil"],
  "set" => [made.("set", gate: "head :not_found unless @item\n    set_response!(ActionDispatch::Response.new)"), ask.("set"), "nil"]
}.freeze
rows = ENV["ONLY"] ? ROWS.merge(ALONE).slice(*ENV["ONLY"].split(",")) : ROWS
SHOP = { "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value, owner)| [name, go, value, "#{owner || "#{name.capitalize}Controller"}#item_of_#{(owner || name).downcase.delete_suffix("controller")}(item)"] }.freeze
FORMS = ROWS.merge(ALONE).to_h { |name, (files, go, value)| [name, [files, "#{go}; $given = $item", value, nil]] }.freeze
