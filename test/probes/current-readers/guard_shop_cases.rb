# frozen_string_literal: true

# A CurrentAttributes attribute written in a controller's unconditional
# before_action chain (with head/redirect_to halting the request) is non-nil
# when returned by a guarded action. Counterexamples covering
# skip_before_action, only/except, inherited controllers, non-halting returns,
# resets after the guard, and direct calls outside the action must stay open.
SHOP = {
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ],
  "write" => {
    "config/routes.rb" => <<~RUBY,
      Rails.application.routes.draw do
        get "guarded", to: "guarded#show"
        get "skipped", to: "skipped#show"
        get "only_other", to: "only_other#show"
        get "except_show", to: "except_show#show"
        get "child_keep", to: "child_keep#show"
        get "child_skip", to: "child_skip#show"
        get "no_halt", to: "no_halt#show"
        get "reset_after", to: "reset_after#show"
        get "direct_call", to: "direct_call#show"
      end
    RUBY
    "app/controllers/guarded_controller.rb" => <<~RUBY,
      class GuardedController < ActionController::Base
        before_action :require_customer

        def show = Current.customer

        private

        def require_customer
          if params[:id].nil?
            head :unauthorized
          else
            Current.customer = Customer.new
          end
        end
      end
    RUBY
    "app/controllers/skipped_controller.rb" => <<~RUBY,
      class SkippedController < ActionController::Base
        before_action :require_customer
        skip_before_action :require_customer, only: :show

        def show = Current.customer

        private

        def require_customer
          if params[:id].nil?
            head :unauthorized
          else
            Current.customer = Customer.new
          end
        end
      end
    RUBY
    "app/controllers/only_other_controller.rb" => <<~RUBY,
      class OnlyOtherController < ActionController::Base
        before_action :require_customer, only: :index

        def show = Current.customer

        private

        def require_customer
          if params[:id].nil?
            head :unauthorized
          else
            Current.customer = Customer.new
          end
        end
      end
    RUBY
    "app/controllers/except_show_controller.rb" => <<~RUBY,
      class ExceptShowController < ActionController::Base
        before_action :require_customer, except: :show

        def show = Current.customer

        private

        def require_customer
          if params[:id].nil?
            head :unauthorized
          else
            Current.customer = Customer.new
          end
        end
      end
    RUBY
    "app/controllers/base_guarded_controller.rb" => <<~RUBY,
      class BaseGuardedController < ActionController::Base
        before_action :require_customer

        private

        def require_customer
          if params[:id].nil?
            head :unauthorized
          else
            Current.customer = Customer.new
          end
        end
      end
    RUBY
    "app/controllers/child_keep_controller.rb" => <<~RUBY,
      class ChildKeepController < BaseGuardedController
        def show = Current.customer
      end
    RUBY
    "app/controllers/child_skip_controller.rb" => <<~RUBY,
      class ChildSkipController < BaseGuardedController
        skip_before_action :require_customer

        def show = Current.customer
      end
    RUBY
    "app/controllers/no_halt_controller.rb" => <<~RUBY,
      class NoHaltController < ActionController::Base
        before_action :require_customer

        def show = Current.customer

        private

        def require_customer
          return if params[:id].nil?

          Current.customer = Customer.new
        end
      end
    RUBY
    "app/controllers/reset_after_controller.rb" => <<~RUBY,
      class ResetAfterController < ActionController::Base
        before_action :require_customer
        before_action :clear_customer

        def show = Current.customer

        private

        def require_customer
          if params[:id].nil?
            head :unauthorized
          else
            Current.customer = Customer.new
          end
        end

        def clear_customer
          Current.reset
          nil
        end
      end
    RUBY
    "app/controllers/direct_call_controller.rb" => <<~RUBY,
      class DirectCallController < ActionController::Base
        before_action :require_customer

        def show = Current.customer

        def bypass = show

        private

        def require_customer
          if params[:id].nil?
            head :unauthorized
          else
            Current.customer = Customer.new
          end
        end
      end
    RUBY
  }
}.freeze

CASES = [
  ["guarded action returns Customer", nil, "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]", "GuardedController#show"],
  ["skip_before_action stays open", nil, "nil", "SkippedController#show"],
  ["only another action stays open", nil, "nil", "OnlyOtherController#show"],
  ["except show stays open", nil, "nil", "ExceptShowController#show"],
  ["inherited guard returns Customer", nil, "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]", "ChildKeepController#show"],
  ["inherited skip stays open", nil, "nil", "ChildSkipController#show"],
  ["return without halt stays open", nil, "nil", "NoHaltController#show"],
  ["reset after guard stays open", nil, "nil", "ResetAfterController#show"],
  ["direct call outside action stays open", nil, "nil", "DirectCallController#show"]
].freeze
