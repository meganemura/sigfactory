# A request runs the filters. A Ruby call in the checked caller does not.
# Keep both the action and its caller so the next round must carry nil.
SHOP = {
  "write" => {
    "sig/rails.rbs" => File.read(File.expand_path("../../support/rails.rbs", __dir__)),
    "app/controllers/parcels_controller.rb" => <<~RUBY,
      class ParcelsController < ActionController::Base
        before_action :load_zone, only: [:show, :edit]
        before_action :load_tag, except: [:index]
        def show = @zone
        def edit = @tag
        def index = nil
        private
        def load_zone = @zone = "west"
        def load_tag = @tag = 3
      end
    RUBY
    "app/models/visitor.rb" => <<~RUBY
      class Visitor
        def test_read = ParcelsController.new.show
      end
    RUBY
  }
}.freeze
CASES = [
  ["Direct action", nil, "nil", "ParcelsController#show"],
  ["Caller skips callbacks", nil, "nil", "Visitor#test_read"],
  ["Dispatched action", nil, '"west"', "ParcelsController#show"],
  ["Other action keeps its filter", nil, "3", "ParcelsController#edit"]
].freeze
