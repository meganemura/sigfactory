# frozen_string_literal: true

# A form builder renders a partial by a name in a value, on the view that Rails gives it.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\n  helper GivenHelper\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ApplicationController\n  def show = @given = 7\nend\n",
    "app/controllers/others_controller.rb" => "class OthersController < ApplicationController\n  def show = @given = \"seven\"\nend\n",
    "app/models/row_builder.rb" => "class RowBuilder < ActionView::Helpers::FormBuilder\n  def row(name) = @template.render(name)\nend\n",
    "app/views/givens/show.html.erb" => "<%= render \"row\" %>\n",
    "app/views/givens/_row.html.erb" => "<%= given_of(@given) %>\n",
    "app/views/others/show.html.erb" => "<%= form_with(url: \"/\", builder: RowBuilder) { |form| form.row([\"givens\", \"row\"].join(\"/\")) } %>\n"
  }
}.freeze

CASES = [
  ["A form builder renders the partial", "$given = :unset; OthersController.action(:show).call(Rack::MockRequest.env_for(\"/\"))[2].each { }; $given", "\"seven\"", "GivenHelper#given_of"]
].freeze
