# frozen_string_literal: true

# A concern's callback that writes a variable only on some ways: a read that
# comes first, or in a request where the write was passed over, gives nil, and
# every other write that can land on the controller counts too.
# [name, expression, run-time value, target]
concern = lambda do |name, variable, body, rest = ""|
  "module #{name}\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_#{variable}\n  end\n\n  def set_#{variable}\n    #{body}\n  end\n#{rest}end\n"
end
controller = lambda do |name, concerns, body|
  "class #{name} < ActionController::Base\n#{concerns.map { "  include #{_1}\n" }.join}\n#{body}end\n"
end
run = ->(name, query = "") { "#{name}.action(:show).call(Rack::MockRequest.env_for(\"/#{query}\")).last.each { }; $seen" }
SHOP = {
  "write" => {
    "app/controllers/concerns/sets_one.rb" => concern["SetsOne", "one", "@one = 1 if params[:one]"],
    "app/controllers/ones_controller.rb" => controller["OnesController", ["SetsOne"], "  def show = render(plain: ($seen = one_now).inspect)\n  def one_now = @one\n"],
    "app/controllers/concerns/sets_two.rb" => concern["SetsTwo", "two", "@two = 1 if params[:two]", "\n  def swap_two = @two = \"s\"\n"],
    "app/controllers/twos_controller.rb" => controller["TwosController", ["SetsTwo"], "  def show\n    swap_two\n    render plain: ($seen = two_now).inspect\n  end\n  def two_now = @two\n"],
    "app/controllers/concerns/sets_three.rb" => concern["SetsThree", "three", "@three = 1 if params[:three]"],
    "app/controllers/concerns/also_three.rb" => concern["AlsoThree", "third", "@three = :sym"],
    "app/controllers/threes_controller.rb" => controller["ThreesController", %w[SetsThree AlsoThree], "  def show = render(plain: ($seen = three_now).inspect)\n  def three_now = @three\n"],
    "app/controllers/concerns/sets_four.rb" => concern["SetsFour", "four", "@four = 1 if params[:four]"],
    "app/controllers/fours_controller.rb" => controller["FoursController", ["SetsFour"], "  def show = render(plain: ($seen = four_now).inspect)\n  def four_now = @four\n"],
    "app/controllers/small_fours_controller.rb" => "class SmallFoursController < FoursController\n  before_action { @four = 2.5 }\nend\n",
    "app/controllers/concerns/sets_five.rb" => concern["SetsFive", "five", "@five = 1 if params[:five]"],
    "app/controllers/fives_controller.rb" => controller["FivesController", ["SetsFive"], "  def show\n    FiveSetter.new(self).call\n    render plain: ($seen = five_now).inspect\n  end\n  def five_now = @five\n"],
    "app/models/five_setter.rb" => "class FiveSetter\n  def initialize(on) = @on = on\n  def call = @on.instance_variable_set(:@five, \"s\")\nend\n",
    "app/controllers/concerns/sets_six.rb" => concern["SetsSix", "six", "@six = 1 if params[:six]"],
    "app/controllers/sixes_controller.rb" => controller["SixesController", ["SetsSix"], "  attr_writer :six\n  def show\n    self.six = \"s\"\n    render plain: ($seen = six_now).inspect\n  end\n  def six_now = @six\n"],
    "app/controllers/concerns/sets_seven.rb" => concern["SetsSeven", "seven", "[1].each { @seven = _1 } if params[:seven]"],
    "app/controllers/sevens_controller.rb" => controller["SevensController", ["SetsSeven"], "  def show = render(plain: ($seen = seven_now).inspect)\n  def seven_now = @seven\n"],
    "app/controllers/eights_controller.rb" => controller["EightsController", ["SetsEight"], "  def show = render(plain: ($seen = eight_now).inspect)\n  def eight_now = @eight\n"],
    "app/controllers/concerns/sets_eight.rb" => concern["SetsEight", "eight", "assign(:eight, \"s\")\n    @eight ||= 1 if params[:eight]", "\n  def assign(name, value) = instance_variable_set(\"@\#{name}\", value)\n"]
  }
}.freeze
CASES = [
  ["a write passed over leaves nil", run["OnesController"], "nil", "OnesController#one_now"],
  ["a write that runs", run["OnesController", "?one=1"], "1", "OnesController#one_now"],
  ["another method of the concern writes another class", run["TwosController"], "\"s\"", "TwosController#two_now"],
  ["another concern writes another class", run["ThreesController"], ":sym", "ThreesController#three_now"],
  ["a controller below writes another class", run["SmallFoursController"], "2.5", "FoursController#four_now"],
  ["an object writes it by its name", run["FivesController"], "\"s\"", "FivesController#five_now"],
  ["a writer writes it", run["SixesController"], "\"s\"", "SixesController#six_now"],
  ["a write in a block passed over", run["SevensController"], "nil", "SevensController#seven_now"],
  ["the app's own `assign` writes on the controller", run["EightsController"], "\"s\"", "EightsController#eight_now"]
].freeze
