# frozen_string_literal: true

# A callback stops the request unless @item holds a value, and a block in the
# class, which Rails runs on the controller for the tag of the page, takes the
# value away after that. It stands alone, since such a block may belong to any
# controller, and then no page of the shop loses its nil.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/controllers/tagged_controller.rb" => <<~RUBY,
      class TaggedController < ActionController::Base
        layout false
        before_action :set_tagged, :require_tagged
        etag { @item = nil }

        def show = fresh_when(etag: "a")

        private

        def set_tagged = @item = params[:id] == "1" ? 7 : nil

        def require_tagged
          head :not_found unless @item
        end
      end
    RUBY
    "app/helpers/tagged_helper.rb" => "module TaggedHelper\n  def item_of_tagged(item)\n    $item = item\n    nil\n  end\nend\n",
    "app/views/tagged/show.html.erb" => "<%= item_of_tagged(@item) %>\n"
  }
}.freeze
CASES = [["tagged", "$item = :unset; (TaggedController.action(:show).call(Rack::MockRequest.env_for(\"/?id=1\"))[2].each { } rescue $error = $!); $item", "nil", "TaggedHelper#item_of_tagged(item)"]].freeze
