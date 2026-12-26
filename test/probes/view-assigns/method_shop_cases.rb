# frozen_string_literal: true

# A page that takes `assign` as a method and takes the variable's value away
# between a test of it and a read.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => <<~RUBY,
      class GivensController < ActionController::Base
        helper GivenHelper

        def show
          @given = 7 unless params[:none]
          @given = nil if params[:none]
        end
      end
    RUBY
    "app/views/givens/show.html.erb" => "<% if @given %><% method(:assign).call({ \"given\" => nil }) %><%= given_of(@given) %><% end %>\n"
  }
}.freeze
CASES = [["assign taken as a method", "$given = :unset; GivensController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "nil", "GivenHelper#given_of"]].freeze
