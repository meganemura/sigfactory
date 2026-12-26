# frozen_string_literal: true

# A method of a class, a module, or a controller that code puts another in
# front of on one object: in a method, or in the block of a callback.
a = "module Ob1a\n  extend ActiveSupport::Concern\n  included { helper_method :ob1z }\n  def ob1z = \"a\"\nend\n"
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => {
  "app/controllers/ob_own_controller.rb" => "class ObOwnController < ActionController::Base\n  helper_method :obowz\n  before_action { define_singleton_method(:obowz) { 1 } }\n  def obowz = \"a\"\nend\n",
  "app/controllers/ob_right_controller.rb" => "class ObRightController < ActionController::Base\n  helper_method :obriz\n  before_action { response.set_header(\"X-Way\", obriz) }\n  def obriz = \"a\"\nend\n",
  "app/models/ob_plain.rb" => "class ObPlain\n  def odd = tap { define_singleton_method(:obplz) { 1 } }\n  def obplz = \"a\"\nend\n",
  "app/models/ob_mod.rb" => "module ObMod\n  def obmoz = \"a\"\nend\n", "app/models/ob_mix.rb" => "class ObMix\n  include ObMod\n  def odd = tap { define_singleton_method(:obmoz) { 1 } }\nend\n",
  "app/controllers/concerns/ob1a.rb" => a, "app/controllers/ob1_controller.rb" => "class Ob1Controller < ActionController::Base\n  include Ob1a\n  before_action { define_singleton_method(:ob1z) { 1 } }\nend\n" } }
CASES = [["right, a callback's block that defines nothing", nil, '"a"', "ObRightController#obriz"], ["own", nil, "1", "ObOwnController::HelperMethods#obowz"], ["own def", nil, "1", "ObOwnController#obowz"], ["plain", nil, "1", "ObPlain#obplz"], ["mod", nil, "1", "ObMod#obmoz"], ["concern helper", nil, "1", "Ob1Controller::HelperMethods#ob1z"], ["concern def", nil, "1", "Ob1a#ob1z"]]
