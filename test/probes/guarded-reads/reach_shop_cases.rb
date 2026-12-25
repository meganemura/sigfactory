# frozen_string_literal: true

# A callback stops the request unless @item holds a value. Active Record hands
# its blocks records, never a controller, so a send there reaches no action. In
# each form a block of such a name is handed the controller all the same, or a
# text hands on a self that is one, and @item is lost or was never asked for.
made = lambda do |name, more = "", calls: ":set_NAME, :require_NAME, only: :act_NAME", body: "item_of_NAME(@item)\n    head :ok unless performed?", files: {}|
  text = "class #{name.capitalize}Controller < ActionController::Base\n  before_action #{calls}\n#{more.gsub(/^(?=.)/, "  ")}\n  def act_#{name}\n    #{body}\n  end\n\n  private\n\n" \
         "  def set_NAME = @item = params[:id] == \"1\" ? 7 : nil\n  def require_NAME\n    head :not_found unless @item\n  end\n  def item_of_NAME(item) = ($item = item)\nend\n"
  { "app/controllers/#{name}_controller.rb" => text, **files }.transform_values { _1.gsub("NAME", name) }
end
ask = ->(name, action: "act_#{name}", query: "id=2") { "$item = :unset; (#{name.capitalize}Controller.action(:#{action}).call(Rack::MockRequest.env_for(\"/?#{query}\")) rescue $error = $!); $item" }
rows = {
  # Right forms: the blocks get records, and the other self is no controller.
  "right" => [made.("right", files: { "app/models/right_sender.rb" => "class RightSender\n  def go(name) = Order.find_each { |order| order.public_send(name) }\n  def packed = [self].inspect\nend\n" }), ask.("right", query: "id=1"), "7"],
  "wiped" => [made.("wiped", "def lose_NAME = @item = nil\n", files: { "app/models/wiped_sender.rb" => "class WipedSender\n  def go(name) = Order.in_batches { |orders| orders.public_send(name) }\n  def packed = [self].inspect\nend\ndef unused_wiped = 1\n" }), ask.("wiped", query: "id=1"), "7"],
  # A call that passes a value runs no def that takes none, unless a def of
  # the name that takes one calls super.
  "given" => [made.("given", files: { "test/models/given_test.rb" => "class GivenTest < ActiveSupport::TestCase\n  test(\"one\") { act_given(1) }\n  def act_other_given(one) = one\nend\n" }), ask.("given", query: "id=1"), "7"],
  "wider" => [made.("wider", "def go_NAME = (extend(WiderOne); call_wider)\n", files: { "app/models/wider_one.rb" => "module WiderOne\n  def act_wider(id) = super()\n  def call_wider = act_wider(1)\nend\n" }), ask.("wider", action: "go_wider"), "nil"],
  "written" => [made.("written", "def go_NAME = (extend(WrittenOne); call_written)\n", files: { "app/models/written_one.rb" => "module WrittenOne\n  define_method(:act_written) { |id| super() }\n  def call_written = act_written(1)\nend\n" }), ask.("written", action: "go_written"), "nil"],
  "computed" => [made.("computed", "def go_NAME = (extend(ComputedOne); call_computed)\n", files: { "app/models/computed_one.rb" => "module ComputedOne\n  %w[computed].each { |name| define_method(\"act_#{name}\") { |id| super() } }\n  def call_computed = act_computed(1)\nend\n" }), ask.("computed", action: "go_computed"), "nil"],
  "defaulted" => [made.("defaulted", "def go_NAME = call_defaulted\n", files: { "app/models/defaulted_one.rb" => "module DefaultedOne\n  def call_defaulted = act_defaulted(1)\nend\n" }).transform_values { _1.sub("def act_defaulted\n", "def act_defaulted(one = 2)\n").sub("def go_defaulted", "include DefaultedOne\n  def go_defaulted") }, ask.("defaulted", action: "go_defaulted"), "nil"],
  # The app's own method of that name, on another object.
  "each" => [made.("each", "def go_NAME = EachHeld.new(self).find_each { |one| one.public_send(params[:way]) }\n", files: { "app/models/each_held.rb" => "class EachHeld\n  def initialize(one) = @one = one\n  def find_each = yield(@one)\nend\n" }), ask.("each", action: "go_each", query: "way=act_each"), "nil"],
  "macro" => [made.("macro", "def go_NAME = MacroHeld.new.run(self)\n", files: { "app/models/macro_held.rb" => "class MacroHeld\n  def self.after_create(&run) = @run = run\n  def self.held = @run\n  after_create { |one| one.public_send(one.params[:way]) }\n  def run(one) = self.class.held.call(one)\nend\n" }), ask.("macro", action: "go_macro", query: "way=act_macro"), "nil"],
  # Active Model gives the macros to a class that is no record.
  "model" => [made.("model", "extend ActiveModel::Callbacks\ndefine_model_callbacks :create\nafter_create { |one| one.public_send(one.params[:way]) }\ndef go_NAME = run_callbacks(:create) { true }\n"), ask.("model", action: "go_model", query: "way=act_model"), "nil"],
  "valid" => [made.("valid", "include ActiveModel::Validations\ninclude ActiveModel::Validations::Callbacks\nbefore_validation { |one| one.public_send(one.params[:way]) }\ndef go_NAME = valid?\n"), ask.("valid", action: "go_valid", query: "way=act_valid"), "nil"],
  # A def of a module, a block in one, and a def at the top of a file hand the controller on.
  "handed" => [made.("handed", "include HandedOn\ndef lose_NAME = @item = nil\n", body: "hand\n    item_of_NAME(@item)\n    head :ok", files: { "app/models/handed_loser.rb" => "class HandedLoser\n  def run(one) = one.lose_handed\nend\n", "app/controllers/concerns/handed_on.rb" => "module HandedOn\n  private def hand = HandedLoser.new.run(self)\nend\n" }), ask.("handed", query: "id=1"), "nil"],
  "hooked" => [made.("hooked", "include HookedOn\ndef lose_NAME = @item = nil\n", files: { "app/models/hooked_loser.rb" => "class HookedLoser\n  def run(one) = one.lose_hooked\nend\n", "app/controllers/concerns/hooked_on.rb" => "module HookedOn\n  def self.included(kind) = kind.before_action { HookedLoser.new.run(self) }\nend\n" }), ask.("hooked", query: "id=1"), "nil"],
  "topped" => [made.("topped", "def lose_NAME = @item = nil\n", body: "hand_topped\n    item_of_NAME(@item)\n    head :ok", files: { "app/models/topped_loser.rb" => "class ToppedLoser\n  def run(one) = one.lose_topped\nend\ndef hand_topped = ToppedLoser.new.run(self)\n" }), "ToppedLoser; #{ask.("topped", query: "id=1")}", "nil"]
}
SHOP = { "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value)| [name, go, value, "#{name.capitalize}Controller#item_of_#{name}(item)"] }.freeze
