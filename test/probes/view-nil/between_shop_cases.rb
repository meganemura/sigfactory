# frozen_string_literal: true

# A callback stops the request unless @item holds a value, and a def of the
# controller, which Rails calls between the action and the page, takes the value
# away after that. It stands alone, since it stands in place of a method of
# Rails that the pages' types are read from.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/controllers/between_controller.rb" => <<~RUBY,
      class BetweenController < ActionController::Base
        layout false
        before_action :set_between, :require_between

        def show = nil

        def default_render
          @item = nil
          super
        end

        private

        def set_between = @item = params[:id] == "1" ? 7 : nil

        def require_between
          head :not_found unless @item
        end
      end
    RUBY
    "app/helpers/between_helper.rb" => "module BetweenHelper\n  def item_of_between(item)\n    $item = item\n    nil\n  end\nend\n",
    "app/views/between/show.html.erb" => "<%= item_of_between(@item) %>\n"
  }
}.freeze
CASES = [["between", "$item = :unset; (BetweenController.action(:show).call(Rack::MockRequest.env_for(\"/?id=1\"))[2].each { } rescue $error = $!); $item", "nil", "BetweenHelper#item_of_between(item)"]].freeze
