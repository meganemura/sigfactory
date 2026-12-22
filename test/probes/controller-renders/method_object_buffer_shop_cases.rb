# frozen_string_literal: true

# As helper_shop_cases, but the helper writes the buffer by a name it
# computes. The gate is per app, so each form is a shop of its own.
SHOP = { "write" => {
  "app/views/pages/show.html.erb" => "<% replace_buffer(\"output\") %>",
  "app/helpers/buffer_helper.rb" => "module BufferHelper\n  def replace_buffer(name) = method(:instance_variable_set).call(\"@\#{name}_buffer\", [\"x\"])\nend\n",
  "app/controllers/pages_controller.rb" => <<~SRC
    class PagesController < ActionController::Base
      def show = render(template: "pages/show", layout: false)
    end
  SRC
} }.freeze
CASES = [["method object buffer write", nil, '["x"]', "PagesController#show"]].freeze
