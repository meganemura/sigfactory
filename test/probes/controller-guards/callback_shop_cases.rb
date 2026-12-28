# frozen_string_literal: true

# The callback runs after the writer. The action sees nil even when
# the condition returns false and skips the callback body.
callbacks = {
  "policy" => "content_security_policy { forget }",
  "rate" => "rate_limit to: 9, within: 1.minute, by: :forget",
  "keyed" => 'rate_limit to: 9, within: 1.minute, by: -> { forget; "key" }',
  "tapped" => "before_action { tap(&:forget) }",
  "returned" => "before_action { itself.forget }",
  "tested" => "before_action(if: -> { forget; false }) { head :ok }",
  "named" => "before_action :remember, if: -> { forget; false }",
  "kept" => "before_action { @seen = true }"
}
SHOP = {
  "write" => callbacks.to_h do |name, macro|
    text = <<~RUBY
      class #{name.capitalize}GuardController < ActionController::Base
        before_action :prepare_item
        #{macro}
        def show
          $given = item
          head :ok
        end
        def item = @item
        def prepare_item = @item = 7
        def forget = @item = nil
        def remember = nil
      end
    RUBY
    ["app/controllers/#{name}_guard_controller.rb", text]
  end
}.freeze
CASES = callbacks.map do |name, macro|
  owner = "#{name.capitalize}GuardController"
  [macro, "$given = :unset; #{owner}.action(:show).call(Rack::MockRequest.env_for('/')); $given", name == "kept" ? "7" : "nil", "#{owner}#item"]
end.freeze
