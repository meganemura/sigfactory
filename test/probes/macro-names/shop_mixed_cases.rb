# frozen_string_literal: true

# The other ways to give one sheet a render of the app's own, each on a method
# of its own name, since every definition counts for every sheet.
KEEP = "\n  attr_reader :kept\n\n  private\n\n"
SHOP = { "write" => {
  "app/models/sheet.rb" => "class Sheet\n  def go = held(1)\n  def show = render(:held)\n#{KEEP}  def held(item) = @kept = item\nend\n",
  "app/models/printing.rb" => "module Printing\n  def render(name) = send(name, \"x\")\nend\n",
  "app/models/desk.rb" => "class Desk\n  def print = Sheet.new.extend(Printing).tap(&:show).kept\nend\n"
} }.freeze
CASES = [["render of a module put on the object", nil, "Desk.new.print", "Sheet#held(item)"]].freeze
