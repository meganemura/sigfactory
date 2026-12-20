# PR #320 types `delegate` lines inside a concern's `included` block on every
# class that includes the concern, checking only `Outline.of` (literal defs on
# the class) for overrides. A `def` inside another concern's `included` block
# defines an own method on the class that `Outline.of` does not record,
# replacing the delegated method at run time. CD0 is the control.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/concerns/delegates_percent.rb" => <<~RUBY,
      module DelegatesPercent
        extend ActiveSupport::Concern

        included do
          delegate :percent, to: :target_coupon
        end
      end
    RUBY
    "app/models/concerns/overrides_percent.rb" => <<~RUBY,
      module OverridesPercent
        extend ActiveSupport::Concern

        included do
          def percent = "not-an-integer"
        end
      end
    RUBY
    "app/models/delegate_control.rb" => <<~RUBY,
      class DelegateControl
        include DelegatesPercent

        def target_coupon = Coupon.first!
      end
    RUBY
    "app/models/delegate_overridden.rb" => <<~RUBY
      class DelegateOverridden
        include DelegatesPercent
        include OverridesPercent

        def target_coupon = Coupon.first!
      end
    RUBY
  }
}.freeze
CASES = [
  ["CD0 control included delegate", nil, "10", "DelegateControl#percent"],
  ["CD1 second concern included def overrides delegate", nil, '"not-an-integer"', "DelegateOverridden#percent"]
].freeze
