# frozen_string_literal: true

# A template ends by reading the view's buffer, so a helper that writes
# the buffer makes the render give what it wrote.
# Reproduce in the booted shop with the files below. The controller
# class method render uses render_to_string, which joins the array.
# The inferred method is the instance action. Run it directly.
#   c = PagesController.new
#   c.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for("/")))
#   c.set_response!(ActionDispatch::Response.new)
#   p c.show
SHOP = { "write" => {
  "app/views/pages/show.html.erb" => "<% replace_buffer %>",
  "app/controllers/pages_controller.rb" => <<~SRC
    class PagesController < ActionController::Base
      helper do
        def replace_buffer
          @output_buffer = ["x"]
        end
      end
      def show = render(template: "pages/show", layout: false)
    end
  SRC
} }.freeze
CASES = [["indirect buffer", nil, '["x"]', "PagesController#show"]].freeze
