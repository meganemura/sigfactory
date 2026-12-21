# A child can use its parent's page after running its own action.
SHOP = {
  "write" => {
    "app/controllers/parcels_controller.rb" => <<~RUBY,
      class ParcelsController < ActionController::Base
        def show
          @badge = "new"
          @weight = 1
        end
      end
    RUBY
    "app/controllers/crates_controller.rb" => <<~RUBY,
      class CratesController < ParcelsController
        def show
          @badge = 3
        end
      end
    RUBY
    "app/views/parcels/show.html.erb" => "<%= @badge %><%= @weight %>\n"
  }
}.freeze
CASES = [
  ["Parent writes a string", nil, '"new"', "Sigfactory::Views::ParcelsController@badge"],
  ["Child writes a number", nil, "3", "Sigfactory::Views::ParcelsController@badge"],
  ["Child skips a write", nil, "nil", "Sigfactory::Views::ParcelsController@weight"]
].freeze
