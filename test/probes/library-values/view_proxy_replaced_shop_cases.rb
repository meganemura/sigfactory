# frozen_string_literal: true
# A booted app whose model gives a controller another helper module while it
# runs, before anything asked for the controller's view.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/cards_controller.rb" => "class CardsController < ActionController::Base\nend\n",
                      "app/helpers/badges_helper.rb" => "module BadgesHelper\n  def mark = \"m\"\nend\n", "app/models/signpost.rb" => <<~RUBY } }.freeze
  class Signpost
    def self.move
      CardsController.helper(Module.new { define_method(:mark) { 5 } })
    end

    def mark
      Signpost.move
      CardsController.helpers.mark
    end
  end
RUBY
CASES = [["LV view replaced", nil, "5", "Signpost#mark"]].freeze
