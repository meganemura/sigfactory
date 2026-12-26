# frozen_string_literal: true

# A public method of a controller that runs in a second way: Rails takes it
# for an action, which each before_action goes ahead of, and a macro of the
# class body names it too, so it also runs before the write.
# [name, nil, run-time value, target]
FORMS = {
  "ahead of the write" => ["before_action :keep\n  before_action :load", "nil"],
  "after an error of an earlier callback" => ["before_action(only: :show) { raise ArgumentError }\n  before_action :load\n  rescue_from ArgumentError, with: :keep", "nil"],
  "as the condition of the write" => ["before_action :load, if: :keep", "nil"],
  "after an action that the write leaves out" => ["before_action :load, except: :show\n  after_action :keep", "nil"],
  "after the write (right)" => ["before_action :load\n  before_action :keep", "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]"]
}.freeze
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n#{FORMS.size.times.map { "  get \"kept#{_1}\", to: \"kept#{_1}#show\"\n" }.join}end\n",
    **FORMS.values.each_with_index.to_h do |(macros, _), at|
      ["app/controllers/kept#{at}_controller.rb", <<~RUBY]
        class Kept#{at}Controller < ActionController::Base
          #{macros}

          def show = head(:ok)

          def keep
            @kept = @loaded
            true
          end

          def kept = @kept

          private

          def load = @loaded = Customer.new
        end
      RUBY
    end
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Kept#{at}Controller@kept"] }.freeze
