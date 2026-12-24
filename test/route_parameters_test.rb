# frozen_string_literal: true
# A controller's params reads a key as a String where every route that
# reaches the read gives the key as a required segment of its path: the
# router puts each segment into the path parameters as a String, over the
# body and the query. A key some route does not give, and a controller
# that writes params, stay as Parameters#[] gives them.
require_relative "test_helper"

class RouteParametersTest < Minitest::Test
  def test_a_segment_key_reads_as_a_string
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "config/routes.rb"), <<~'ROUTES')
        Rails.application.routes.draw do
          resources :parcels, only: [:show, :index] do
            resources :stamps, only: :show
          end
          get "/latest(/:id)", to: "stamps#show"
        end
      ROUTES
      File.write(File.join(dir, "app/controllers/parcels_controller.rb"), <<~'APP')
        class ParcelsController < ActionController::Base
          before_action :find_parcel, only: :show

          def show = @code

          def index = params[:page]

          private

          def find_parcel
            @code = params[:id]
          end
        end
      APP
      File.write(File.join(dir, "app/controllers/stamps_controller.rb"), <<~'APP')
        class StampsController < ActionController::Base
          def show
            [params[:parcel_id], params[:id]]
          end
        end
      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      parcels = File.read(File.join(dir, "sig/sigfactory/parcels_controller.rbs"))
      assert_match(/def params: \(\) -> ::Sigfactory::RouteParameters::ParcelsController$/, parcels)
      declared = File.read(File.join(dir, "sig/sigfactory/_route_parameters.rbs"))
      assert_match(/module RouteParameters\n    class ParcelsController < ::ActionController::Parameters\n      def \[\]: \(:id \| "id"\) -> ::String\n/, declared)
      # show reads @code, which the filter writes from the segment.
      assert_match(/def show: \(\) .*-> ::String$/, parcels)
      assert_match(/^  @code: ::String$/, parcels)
      # The filter does not run for index, whose route has no :id; a key
      # no route gives stays untyped.
      refute_match(/def index: \(\) .*-> ::String/, parcels)
      # /latest gives :id as an optional segment and no :parcel_id, so
      # neither key of the stamps controller holds.
      stamps = File.read(File.join(dir, "sig/sigfactory/stamps_controller.rbs"))
      refute_match(/RouteParameters/, stamps)
    end
  end

  # A concern's method runs on each controller that includes it, so its read
  # holds only where every route of all of them gives the key.
  def test_a_concern_reads_the_key_that_all_its_controllers_get
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers/concerns"))
      File.write(File.join(dir, "config/routes.rb"), <<~'ROUTES')
        Rails.application.routes.draw do
          resources :parcels, only: [] do
            resources :stamps, only: [:show, :index]
            resources :labels, only: :index
          end
        end
      ROUTES
      File.write(File.join(dir, "app/controllers/concerns/parcel_scoped.rb"), <<~'APP')
        module ParcelScoped
          private

          def parcel_code = params[:parcel_id]

          def own_code = params[:id]
        end
      APP
      %w[Stamps Labels].each do |name|
        File.write(File.join(dir, "app/controllers/#{name.downcase}_controller.rb"), <<~APP)
          class #{name}Controller < ActionController::Base
            include ParcelScoped

            def index = head(:ok)
          end
        APP
      end
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      scoped = File.read(File.join(dir, "sig/sigfactory/parcel_scoped.rbs"))
      assert_match(/def params: \(\) -> ::Sigfactory::RouteParameters::ParcelScoped$/, scoped)
      assert_match(/def parcel_code: \(\) .*-> ::String$/, scoped)
      # Only one route of the two controllers gives :id.
      refute_match(/def own_code: \(\) .*-> ::String/, scoped)
    end
  end

  # A write of the key on the way, here an Integer in a filter, keeps every
  # read of it as Parameters#[] gives it.
  def test_a_controller_that_writes_the_key_keeps_it_untyped
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  resources :parcels, only: :show\nend\n")
      File.write(File.join(dir, "app/controllers/parcels_controller.rb"), <<~'APP')
        class ParcelsController < ActionController::Base
          before_action { params[:id] = 7 }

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
