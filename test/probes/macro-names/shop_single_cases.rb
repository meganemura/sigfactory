# frozen_string_literal: true

# A way to give one sheet a render of the app's own. It has a file of its own,
# since one such definition counts for every sheet.
KEEP = "\n  attr_reader :kept\n\n  private\n\n"
SHOP = { "write" => {
  "app/models/sheet.rb" => "class Sheet\n  def go = held(1)\n  def show = render(:held)\n#{KEEP}  def held(item) = @kept = item\nend\n",
  "app/models/desk.rb" => "class Desk\n  def print = Sheet.new.tap { |one| one.define_singleton_method(:render) { |name| send(name, \"x\") } }.tap(&:show).kept\nend\n"
} }.freeze
CASES = [["render of one object", nil, "\"x\"", "Sheet#held(item)"]].freeze
