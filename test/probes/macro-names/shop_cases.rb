# frozen_string_literal: true

# A class macro of Rails names a method that it runs with no argument, or a
# call on self takes the name as data (DataNames). The method then keeps the
# type that its visible calls give, but for a method that a call with nothing
# can run, and for a call that a method of the app may answer. Each value is
# what Ruby gave in the booted shop (Rails 8.1.4.1). Run with bin/probe.
KEEP = "\n  attr_reader :kept\n\n  private\n\n"
held = ->(name, given = "item") { "#{KEEP}  def #{name}(#{given}) = @kept = item\n" }
sheet = lambda do |name, more = ""|
  "class #{name}\n  def go = #{name.downcase}_held(1)\n  def show = render(:#{name.downcase}_held)\n#{more}#{held["#{name.downcase}_held"]}end\n"
end
RUNS = "render(name) = send(name, \"x\")"
SHOP = { "write" => {
  "app/models/crate.rb" => "class Crate\n  def go = crate_held(1)\n#{held["crate_held"]}end\n",
  "app/models/crate_state.rb" => "class CrateState < ActiveSupport::CurrentAttributes\n  attribute :user, :crate_held\nend\n",
  "app/models/crate_lid.rb" => "class CrateLid\n  include ActiveModel::Model\n  validates :lid_held, presence: true, if: :lid_on\n  def go = [lid_held(1), lid_on(1)]\n#{held["lid_held", "item = nil"]}  def lid_on(item = nil) = @kept = item || true\nend\n",
  "app/controllers/crates_controller.rb" => "class CratesController < ActionController::Base\n  before_action :crate_shown\n  def go = crate_shown(1)\n#{held["crate_shown", "item = nil"]}end\n",
  # The control of render: another class has one, which no sheet answers.
  "app/models/apart.rb" => sheet["Apart"],
  "app/models/printer.rb" => "class Printer\n  def #{RUNS}\nend\n",
  "app/models/above.rb" => sheet["Above"],
  "app/models/below.rb" => "class Below < Above\n  def #{RUNS}\nend\n",
  "app/models/base_sheet.rb" => "class BaseSheet\n  def #{RUNS}\nend\n",
  "app/models/under.rb" => sheet["Under"].sub("class Under", "class Under < BaseSheet")
} }.freeze
CASES = [
  ["control of a macro", nil, "1", "Crate#crate_held(item)"],
  ["control of render", nil, "1", "Apart#apart_held(item)"],
  ["a check reads a method that takes nothing too", nil, "CrateLid.new.tap(&:valid?).then { _1.send(:lid_held) }", "CrateLid#lid_held(item)"],
  ["a condition runs a method that takes nothing too", nil, "nil", "CrateLid#lid_on(item)"],
  ["a filter runs a method that takes nothing too", nil, "nil", "CratesController#crate_shown(item)"],
  ["render of a class below", nil, "Below.new.tap(&:show).kept", "Above#above_held(item)"],
  ["render of a class above", nil, "Under.new.tap(&:show).kept", "Under#under_held(item)"]
].freeze
