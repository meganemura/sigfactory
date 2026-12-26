# frozen_string_literal: true

# A block takes the view under another name, and an object renders with it.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
    "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show = @given = \"seven\"\nend\n",
    "app/models/kept_row.rb" => "class KeptRow\n  def initialize(page) = @page = page\n\n  def show(name) = @page.render(name)\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n",
    "app/views/others/show.html.erb" => "<%= tap { |view| break KeptRow.new(view).show([\"givens\", \"row\"].join(\"/\")) } %>\n"
  }
}.freeze

CASES = [
  ["The view as a block's parameter", "$given = :unset; OthersController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
