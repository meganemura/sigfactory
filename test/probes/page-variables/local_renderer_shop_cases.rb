# frozen_string_literal: true

# A service with a local object does not receive a controller renderer.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n",
    "app/models/page_maker.rb" => <<~RUBY
      class PageMaker
        def initialize(renderer) = @renderer = Object.new
        def go(name) = @renderer.render(name)
        def plain = 7
      end
    RUBY
  }
}.freeze
CASES = [
  ["page rendered by its action", nil, "7", "GivenHelper#given_of"],
  ["unrelated method of the service", nil, "7", "PageMaker#plain"]
].freeze
