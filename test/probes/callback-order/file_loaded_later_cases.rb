# frozen_string_literal: true

# A file that the boot does not load opens the controller again and drops the callback.
# The variable is nil in an action, so its type keeps nil.
ZONED = "module HeldZoned\n  extend ActiveSupport::Concern\n  included do\n    before_action :set_zone\n  end\n  private def set_zone\n    @zone = \"west\"\n  end\n  private def zone_name = @zone\nend\n"
HELD = "class HeldController < ActionController::Base\n  include HeldZoned\n  def show = render(plain: zone_name.to_s)\nend\n"
SHOP = { "write" => { "app/controllers/concerns/held_zoned.rb" => ZONED, "app/controllers/held_controller.rb" => HELD, "lib/late.rb" => "class HeldController\n  skip_before_action :set_zone\nend\n" } }.freeze
CASES = [["a file loaded later", nil, "nil", "HeldController@zone"]].freeze
