# frozen_string_literal: true

# PageMaker.new(ApplicationController.renderer).go("givens/show") runs
# the template without GivensController#show setting @given.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n",
    "app/models/holder.rb" => "class Holder; def initialize(renderer) = @engine = renderer; end\n",
    "app/models/page_maker.rb" => <<~RUBY
      class PageMaker < Holder
        def renderer = @engine
        def go(name) = renderer.render(name)
        def plain = 7
      end
    RUBY
  }
}.freeze
CASES = [
  ["renderer from a reader of an inherited variable", nil, "nil", "GivenHelper#given_of"],
  ["unrelated method of the service", nil, "7", "PageMaker#plain"]
].freeze
