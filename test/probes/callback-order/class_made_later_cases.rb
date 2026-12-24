# frozen_string_literal: true

# A class that a method makes from the controller drops the callback, and no booted app holds it.
# The variable is nil in an action, so its type keeps nil.
ZONED = "module HeldZoned\n  extend ActiveSupport::Concern\n  included do\n    before_action :set_zone\n  end\n  private def set_zone\n    @zone = \"west\"\n  end\n  private def zone_name = @zone\nend\n"
HELD = "class HeldController < ActionController::Base\n  include HeldZoned\n  def show = render(plain: zone_name.to_s)\nend\n"
SHOP = { "write" => { "app/controllers/concerns/held_zoned.rb" => ZONED, "app/controllers/held_controller.rb" => HELD, "app/models/more.rb" => "class More\n  def self.small = @small ||= Class.new(HeldController) { skip_before_action :set_zone }\nend\n" } }.freeze
CASES = [["a class made later", nil, "nil", "HeldController@zone"]].freeze
