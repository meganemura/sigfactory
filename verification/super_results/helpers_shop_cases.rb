# frozen_string_literal: true

# What a controller's `helpers` gives where its view is not the view of a
# template: with no controller, with variables of another moment, and with
# another body given to the kept view or its module once the app runs.
# ONLY names the one form of the shop. values.rb gives the values.
#
# A form: statements of the controller's body, the body of its helper module,
# the app's other code, the value, and the method asked for.

LOUD = "module Loud\n  def badge = 5\nend\n"
CONCERN = "module Loud\n  extend ActiveSupport::Concern\n  included do\n    helper { def badge = 5 }\n  end\nend\n"
LATE = ->(line) { "class Loader\n  def self.go = #{line}\nend\n" }
NEW = "def badge = \"new\""
ASK = "class Signpost\n  def go = CardsController.helpers.%s\nend\n"
ON_CLASS = "Signpost#go"
ON_OBJECT = "CardsController#one"
FORMS = {
  "control" => ["", NEW, "", "\"new\"", ON_CLASS],
  "control, on an object" => ["def one = helpers.badge", NEW, "", "\"new\"", ON_OBJECT],
  "a variable, on the class" => ["before_action { @card = 1 }\n  def show = render(inline: \"\")", "def badge = @card", "", "nil", ON_CLASS],
  "a variable written after the first call" => ["def one\n    helpers.badge\n    @card = 1\n    helpers.badge\n  end", "def badge = @card", "", "nil", ON_OBJECT],
  "a variable that the helper keeps" => ["", "def badge = @kept ||= \"new\"", LATE.("CardsController.helpers.instance_variable_set(:@kept, 5)"), "5", ON_CLASS],
  "control, helper_method" => ["helper_method :grid\n  def grid = \"a\"\n  def one = helpers.grid", NEW, "", "\"a\"", ON_OBJECT],
  "helper_method, no controller" => ["helper_method :grid\n  def grid = \"a\"", NEW, "", "\"a\"", ON_CLASS, "grid"],
  "helper_method, display" => ["helper_method :display\n  def display = \"grid\"", NEW, "", "nil", ON_CLASS, "display"],
  "helper_method, to_h" => ["helper_method :to_h\n  def to_h = 3", NEW, "", "{}", ON_CLASS, "to_h"],
  "helper_method, format" => ["helper_method :format\n  def format(text) = 3", NEW, "", "\"a\"", ON_CLASS, "format(\"a\")"],
  "helper_method, blank?" => ["helper_method :blank?\n  def blank? = 3", NEW, "", "true", ON_CLASS, "blank?"],
  "extend on the kept view" => ["", NEW, LOUD + LATE.("CardsController.helpers.extend(Loud)"), "5", ON_CLASS],
  "a def on the kept view" => ["", NEW, "class Loader\n  def self.go\n    view = CardsController.helpers\n    def view.badge = 5\n  end\nend\n", "5", ON_CLASS],
  "the module of the helpers" => ["", NEW, LATE.("CardsController.modules_for_helpers([:cards])[0].module_eval { define_method(:badge) { 5 } }"), "5", ON_CLASS],
  "helper by a spelled send" => ["", NEW, LOUD + LATE.("CardsController.public_send(:helper, Loud)"), "5", ON_CLASS],
  "helper by a method object" => ["", NEW, LOUD + LATE.("[Loud].each(&CardsController.method(:helper))"), "5", ON_CLASS],
  "helper in a class method" => ["def self.louder = helper(Loud)", NEW, LOUD, "5", ON_CLASS],
  "helper with a block in a class method" => ["def self.louder = helper { def badge = 5 }", NEW, "", "5", ON_CLASS],
  "helper in class_eval" => ["", NEW, LOUD + LATE.("CardsController.class_eval { helper Loud }"), "5", ON_CLASS],
  "helper in a class made in code" => ["def one = helpers.badge", NEW, LOUD + LATE.("Class.new(CardsController) { helper Loud }"), "5", ON_OBJECT],
  "helper in a concern included later" => ["def self.louder = include(Loud)", NEW, CONCERN, "5", ON_CLASS],
  "helper_method in a class method" => ["def self.louder = helper_method(:badge)\n  def badge = 5\n  def one = helpers.badge", NEW, "", "5", ON_OBJECT],
  "helper_method in class_eval" => ["def badge = 5\n  def one = helpers.badge", NEW, LATE.("CardsController.class_eval { helper_method :badge }"), "5", ON_OBJECT],
  "helper_attr in a class method" => ["attr_accessor :badge\n  def self.louder = helper_attr(:badge)\n  def one = helpers.badge", NEW, "", "nil", ON_OBJECT],
  "helper_method on the class" => ["def badge = 5\n  def one = helpers.badge", NEW, LATE.("CardsController.helper_method(:badge)"), "5", ON_OBJECT],
  "helper_method by a spelled send" => ["def badge = 5\n  def one = helpers.badge", NEW, LATE.("CardsController.send(:helper_method, :badge)"), "5", ON_OBJECT],
  "helper from an action" => ["def one = helpers.badge\n  def show = self.class.instance_exec { helper Loud }", NEW, LOUD, "5", ON_OBJECT],
  "helper at boot, in the class body" => ["helper Loud", NEW, LOUD, "5", ON_CLASS],
  "helper on a class in a local" => ["", NEW, LOUD + LATE.("CardsController.then { |one| one.helper(Loud) }"), "5", ON_CLASS]
}.freeze
ONLY = ENV.fetch("ONLY")
head, helper, extra, value, target, call = FORMS.fetch(ONLY)
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
  "app/controllers/cards_controller.rb" => "class CardsController < ActionController::Base\n  #{head}\nend\n",
  "app/helpers/cards_helper.rb" => "module CardsHelper\n  #{helper}\nend\n",
  "app/models/loader.rb" => extra[/^class Loader.*/m] || "class Loader\nend\n",
  "app/models/loud.rb" => extra[/\Amodule Loud.*?^end\n/m] || "module Loud\nend\n",
  "app/models/signpost.rb" => format(ASK, call || "badge")
} }.freeze
CASES = [["helpers: #{ONLY}", nil, value, target]].freeze
