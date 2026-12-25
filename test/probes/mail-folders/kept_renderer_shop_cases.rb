# frozen_string_literal: true

# A renderer that code keeps in a variable runs a page with no action before it. The
# text that hands the renderer over counts.
SHOP = {
  "config" => ["Sigfactory.check_templates = true"],
  "write" => {
    "app/helpers/given_helper.rb" => "module GivenHelper\n  def given_of(given) = ($given = given)\nend\n",
    "app/controllers/givens_controller.rb" => "class GivensController < ActionController::Base\n  helper GivenHelper\n  def show = @given = 7\nend\n",
    "app/views/givens/show.html.erb" => "<%= given_of(@given) %>\n",
    "app/models/page_maker.rb" => "class PageMaker\n  def self.start(name) = new(GivensController.renderer).go(name)\n  def initialize(renderer) = @renderer = renderer\n  def go(name) = @renderer.render(name)\nend\n"
  }
}.freeze
CASES = [
  ["a page that a kept renderer runs", "$given = :unset; PageMaker.start(\"givens/show\"); $given", "nil", "GivenHelper#given_of"]
].freeze
