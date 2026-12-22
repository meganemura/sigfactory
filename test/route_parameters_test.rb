# frozen_string_literal: true
# A controller's params gives untyped for a key that every route gives as a
# segment of its path. The router writes a String there, but any code that
# is handed the request may write another value before the read, and no
# reading of the app's files finds all of it (test/probes/route-parameters).
require_relative "test_helper"

class RouteParametersTest < Minitest::Test
  def test_a_segment_key_stays_untyped
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  resources :parcels, only: :show\nend\n")
      File.write(File.join(dir, "app/controllers/parcels_controller.rb"), <<~'APP')
        class ParcelsController < ActionController::Base
          def show = params[:id]
        end
      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      refute_match(/RouteParameters/, File.read(File.join(dir, "sig/sigfactory/parcels_controller.rbs")))
      refute File.exist?(File.join(dir, "sig/sigfactory/_route_parameters.rbs"))
    end
  end
end
