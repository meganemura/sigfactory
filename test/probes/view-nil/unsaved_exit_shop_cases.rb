# An implicit render after a return can still see a new record.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/placed_helper.rb" => "module PlacedHelper\n  def timestamp_of(value) = ($given = value)\nend\n",
    "app/controllers/placed_controller.rb" => <<~RUBY,
      class PlacedController < ActionController::Base
        helper PlacedHelper
        def show
          @order = Order.new
          return if params[:blank]
          @order = Order.find(params[:id])
        end
      end
    RUBY
    "app/views/placed/show.html.erb" => "<%= timestamp_of(@order.created_at) %>\n"
  }
}.freeze
CASES = [
  ["An early render reads the unsaved timestamp", '$given = :unset; PlacedController.action(:show).call(Rack::MockRequest.env_for("/?blank=1"))[2].each { }; $given', "nil", "PlacedHelper#timestamp_of"]
].freeze
