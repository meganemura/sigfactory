# frozen_string_literal: true

# A class around another object hands on each call that it does not define.
# The variable is nil in an action, so its type keeps nil.
ZONED = "module HeldZoned\n  extend ActiveSupport::Concern\n  included do\n    before_action :set_zone\n  end\n  private def set_zone\n    @zone = \"west\"\n  end\n  private def zone_name = @zone\nend\n"
HELD = "class HeldController < ActionController::Base\n  include HeldZoned\n  def show = render(plain: zone_name.to_s)\nend\n"
SHOP = { "write" => { "app/controllers/concerns/held_zoned.rb" => ZONED, "app/controllers/held_controller.rb" => HELD, "app/models/more.rb" => "class More < SimpleDelegator\n  def run = show\nend\n" } }.freeze
CASES = [["a delegator", nil, "nil", "HeldController@zone"]].freeze
