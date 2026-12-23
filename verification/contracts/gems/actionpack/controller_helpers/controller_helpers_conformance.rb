# frozen_string_literal: true

# Makes a controller with a helper, and one below it whose helper module
# answers the same name. It hands the contract the class that each `helpers`
# gives, what the helper answers there, whether a second read gives the same
# view, and what the view of a class holds as its controller.

require_relative "../../../conformance"

module ControllerHelpersConformance
  module Badges
    def badge = "own"
  end

  module Loud
    def badge = "other"
  end
end

Contracts::Conformance.run("controller_helpers", plan: :required) do |check|
  require "action_controller"
  require "action_view"

  above = Class.new(ActionController::Base) { helper ControllerHelpersConformance::Badges }
  below = Class.new(above) { helper ControllerHelpersConformance::Loud }
  made = lambda do |controller|
    controller.new.tap { _1.set_request!(ActionDispatch::TestRequest.create) }
  end

  check.observing do
    kind = ->(view) { [view.class.ancestors.include?(ActionView::Base) ? "ActionView::Base" : view.class.name, view.badge] }
    object = made.(above)
    check.saw(
      object: kind.(object.helpers), class: kind.(above.helpers), below: kind.(made.(below).helpers),
      kept: object.helpers.equal?(object.helpers) && above.helpers.equal?(above.helpers),
      controller_of_class: above.helpers.controller.class.name
    )
  end
end
