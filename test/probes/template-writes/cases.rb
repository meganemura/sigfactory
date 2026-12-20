# Compiled stores must dominate every read on the page. A partial has no
# such guarantee about its host. The buffer is never a page scalar.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/services/rounded_price.rb" => "module RoundedPrice; end\n",
    "app/controllers/parcels_controller.rb" => <<~RUBY,
      class ParcelsController < ActionController::Base
        def show; end
        def edit; end
        def index; end
      end
    RUBY
    "app/views/parcels/show.html.erb" => '<% @heading = "West" %><h1><%= @heading %></h1>',
    "app/views/parcels/edit.html.erb" => '<%= @badge %><% @badge = 1 %>',
    "app/views/parcels/index.html.erb" => '<% @rank = 1 if params[:rank] %><%= @rank %>'
  }
}.freeze
CASES = [
  ["Literal before output", nil, '"West"', "Sigfactory::Views::ParcelsController@heading"],
  ["Read before the store", nil, "nil", "Sigfactory::Views::ParcelsController@badge"],
  ["Conditional store", nil, "nil", "Sigfactory::Views::ParcelsController@rank"]
].freeze
