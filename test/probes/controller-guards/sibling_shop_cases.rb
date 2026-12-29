# frozen_string_literal: true
# The condition on CoinController cannot clear the ledger total.
SHOP = {
  "write" => {
    "app/controllers/ledger_controller.rb" => <<~RUBY
      module LedgerChecks
        ACTIVE = -> { true }
      end
      class LedgerController < ActionController::Base
        before_action :count, if: :reset
        before_action { reset }
        before_action :load_total
        CHECKS = [:audit_enabled?]
        before_action :record, if: CHECKS
        before_action :review, if: CHECKS
        active = -> { true }
        before_action :report, if: active
        OPTIONS = { if: :audit_enabled? }.freeze
        before_action :publish, **OPTIONS
        before_action(**OPTIONS) { @seen = true }
        before_action(if: active) { @other = true }
        before_action :notify, if: LedgerChecks::ACTIVE
        before_action :read, if: Proc.new { true }
        before_action :remember, if: (-> { true })
        module Checks
          ACTIVE = -> { true }
        end
        before_action :inspect_total, if: Checks::ACTIVE
        before_action { @names = @tags.map(&:strip) }
        before_action { @location = request.path.strip }
        before_action { @parts = params.fetch(:tags, []).compact.map(&:strip) }
        before_action { @tags.clear }
        CHECK = -> { true }.freeze
        before_action :log, if: CHECK
        before_action :track, if: proc { true }
        before_action { params.delete(:id) }
        before_action { session.delete(:id) }
        before_action { session.to_hash.delete(:id) }
        before_action { params[:id].to_s.strip }
        before_action { params.fetch(:tags, []).map(&:strip) }
        before_action { %w[a].first.strip }
        before_action { "abc".dup.strip }
        before_action { %w[a b].map(&:strip) }
        before_action { [].each(&:reset) }
        before_action :audit, if: :audit_enabled?
        before_action :refresh, only: :edit, if: :reset
        def edit = head :ok
        def count = nil
        def refresh = nil
        def show
          $given = @total.succ
          head :ok
        end
        def total = @total
        private
        def log = nil
        def track = nil
        def delete(id) = @total = nil
        def strip = @total = nil
        def clear = @total = nil
        def record = nil
        def review = nil
        def report = nil
        def publish = nil
        def notify = nil
        def read = nil
        def remember = nil
        def inspect_total = nil
        def load_total
          @tags = " one, two ".split(",")
          @tags = @tags.dup
          @total = 7
        end
        def reset = @total = nil
        def audit_enabled? = true
        def audit = nil
      end
      LedgerAlias ||= LedgerController
      class LedgerAlias < ActionController::Base
        before_action(only: :edit) { reset }
      end
      class :: LedgerController
        before_action(only: :edit) { reset }
      end
      module Vault
        class Object::LedgerController < ActionController::Base
          before_action(only: :edit) { reset }
        end
        class LedgerController < ActionController::Base
          before_action :audit, if: :reset
          def audit = nil
          def reset = @count = nil
        end
      end
      class CoinController < ActionController::Base
        before_action :count, if: :reset
        def count = nil
        def reset = @count = nil
        def broken = 7.fictitious
      end
    RUBY
  }
}.freeze
CASES = [
  ["An unrelated condition leaves the total intact", "LedgerController.action(:show).call(Rack::MockRequest.env_for(%q[/])); $given - 1", "7", "LedgerController#total"]
].freeze
