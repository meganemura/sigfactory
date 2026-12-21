# frozen_string_literal: true

require "minitest/autorun"
require_relative "effective_routes"

class EffectiveNotesController < ActionController::Base
  before_action :load_note, only: :show

  def show
    render plain: (@ran ? "yes" : "no")
  end
  alias index show

  private

  def load_note
    @ran = true
  end
end

class EffectiveRoutesTest < Minitest::Test
  def test_effective_scope
    routes = ActionDispatch::Routing::RouteSet.new
    routes.draw { resources :effective_notes, only: %i[index show] }
    controller = EffectiveNotesController
    body = controller.instance_method(:load_note)
    rules = VerifiedChanges::EffectiveRoutes
    samples = []
    capture = lambda do |expected|
      samples << rules.sample(controller, routes.routes, "id", body)
      observed = %w[/effective_notes /effective_notes/1].map do |path|
        status, _, response = routes.call(Rack::MockRequest.env_for(path))
        assert_equal 200, status
        response.each.to_a.join
      end
      assert_equal expected, observed
    end
    capture.call(%w[no yes])
    controller.before_action :load_note
    capture.call(%w[yes yes])
    controller.skip_before_action :load_note, only: :index
    capture.call(%w[no yes])
    controller.before_action :load_note, except: :show
    capture.call(%w[yes no])
    controller.before_action :load_note, only: :edit
    samples << rules.sample(controller, routes.routes, "id", body)
    controller.define_method(:load_note) { @ran = false }
    samples << rules.sample(controller, routes.routes, "id", body)
    assert_equal %i[renewed insufficient renewed insufficient insufficient unavailable], rules.check_samples(samples)
  end
end
