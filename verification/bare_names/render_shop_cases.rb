# frozen_string_literal: true

# `render :held` is data while Rails' own render answers it. Each form gives
# the call another body by a way that is no def in the class or above it.
# ONLY names the one form of the shop.

SEND = "def render(name) = @sheet.send(name, \"x\")"
PRINTER = "class Printer\n  def initialize(sheet) = @sheet = sheet\n  #{SEND}\nend\n"
# A class apart from the sheet, whose render sends to itself.
APART = "class Printer\n  def render(name) = send(name, \"x\")\nend\n"
# What the sheet inherits from, what its body adds, its show, and how a desk
# makes one.
FORMS = {
  "control" => ["", "", "render(:held)", "Sheet.new"],
  "delegate" => ["", "delegate :render, to: :printer\n  def printer = Printer.new(self)", "render(:held)", "Sheet.new"],
  "def_delegator" => ["", "extend Forwardable\n  def_delegator :printer, :render\n  def printer = Printer.new(self)", "render(:held)", "Sheet.new"],
  "def_delegators" => ["", "extend Forwardable\n  def_delegators :printer, :render\n  def printer = Printer.new(self)", "render(:held)", "Sheet.new"],
  "alias of another method" => ["", "def draw(name) = send(name, \"x\")\n  alias render draw", "render(:held)", "Sheet.new"],
  "SimpleDelegator" => [" < SimpleDelegator", "", "render(:held)", "Sheet.new(nil).tap { |one| one.__setobj__(Printer.new(one)) }"],
  "DelegateClass" => [" < DelegateClass(Printer)", "", "render(:held)", "Sheet.new(nil).tap { |one| one.__setobj__(Printer.new(one)) }"],
  "delegate_missing_to" => ["", "delegate_missing_to :printer\n  def printer = Printer.new(self)", "render(:held)", "Sheet.new"],
  "method_missing" => ["", "def method_missing(name, *given) = Printer.new(self).public_send(name, *given)\n  def respond_to_missing?(*) = true", "render(:held)", "Sheet.new"],
  "method_missing, one name" => ["", "def method_missing(name, given) = Printer.new(self).render(given)\n  def respond_to_missing?(*) = true", "render(:held)", "Sheet.new"],
  "a method object handed on" => ["", "", "render(:held)", "Sheet.new.tap { |one| one.define_singleton_method(:render, &Printer.new(one).method(:render)) }"],
  "alias of another method, in a class below" => ["", "", "render(:held)", "Low.new", "class Low < Sheet\n  def draw(name) = send(name, \"x\")\n  alias render draw\nend\n"],
  "alias_method with strings" => ["", "def draw(name) = send(name, \"x\")\n  alias_method \"render\", \"draw\"", "render(:held)", "Sheet.new"],
  "a class below, made in code" => ["", "", "render(:held)", "Low::MADE.new", "class Low\n  MADE = Class.new(Sheet) { def render(name) = send(name, \"x\") }\nend\n"],
  "a class below, by its name" => ["", "", "render(:held)", "Low.new", "class Low < \"Sheet\".constantize\n  def render(name) = send(name, \"x\")\nend\n"],
  "a class below, in a script" => ["", "", "render(:held)", "Low.new", nil, "class Low < Sheet\n  def render(name) = send(name, \"x\")\nend\n"],
  "a class of a constant" => [" < BASES.first", "", "render(:held)", "Sheet.new"]
}.freeze
ONLY = ENV.fetch("ONLY")
above, more, show, made, low, script = FORMS.fetch(ONLY)
SHOP = { "write" => {
  "config/initializers/bases.rb" => "class PaperBase\n  def render(name) = send(name, \"x\")\nend\nBASES = [PaperBase].freeze\n",
  "app/models/sheet.rb" => "class Sheet#{above}\n  def go = held(1)\n  def show = #{show}\n  #{more}\n  attr_reader :kept\n\n  private\n\n  def held(item) = @kept = item\nend\n",
  "app/models/printer.rb" => made.include?("Printer") || above.include?("Printer") || more.include?("rinter") ? PRINTER : APART,
  **(script ? {} : { "app/models/low.rb" => low || "class Low\nend\n" }),
  "script/low.rb" => script || "",
  "app/models/desk.rb" => "class Desk\n  def print = #{made}.tap(&:show).kept\nend\n"
} }.freeze
CASES = [["render: #{ONLY}", nil, ONLY == "control" ? "1" : "\"x\"", "Sheet#held(item)"]].freeze
