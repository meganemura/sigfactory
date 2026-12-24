# frozen_string_literal: true

# A writer of Active Support puts other callbacks in place.
# The variable is nil in an action, so its type keeps nil.
ZONED = "module HeldZoned\n  extend ActiveSupport::Concern\n  included do\n    before_action :set_zone\n  end\n  private def set_zone\n    @zone = \"west\"\n  end\n  private def zone_name = @zone\nend\n"
HELD = "class HeldController < ActionController::Base\n  include HeldZoned\n  def show = render(plain: zone_name.to_s)\nend\n"
SHOP = { "write" => { "app/controllers/concerns/held_zoned.rb" => ZONED, "app/controllers/held_controller.rb" => HELD, "app/models/more.rb" => "class More\n  def run = HeldController._process_action_callbacks = HeldController.superclass._process_action_callbacks\nend\n" } }.freeze
CASES = [["a chain written", nil, "nil", "HeldController@zone"]].freeze
