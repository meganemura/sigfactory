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
      assert_includes declared, <<~RBS.gsub(/^/, "  ")
        module RouteParameters
          class ParcelsController < ::ActionController::Parameters
            def []: (:id | "id") ?{ (untyped) -> untyped } -> ::String
                  | (untyped key) ?{ (untyped) -> untyped } -> untyped
          end
      RBS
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

  # A controller test hands the key of the path itself. A column that the
  # facts show to read a String gives one, and a list from anywhere does not.
  def test_a_controller_test_may_hand_the_key_a_string_column
    { "tracking_shipments(:one).number" => true, "[tracking_shipments(:one).number]" => false }.each do |given, typed|
      Dir.mktmpdir do |dir|
        Shop.copy(dir, database: true)
        File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n", mode: "a")
        config = File.join(dir, "config/application.rb")
        File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
        FileUtils.mkdir_p([File.join(dir, "app/controllers"), File.join(dir, "test/controllers"), File.join(dir, "test/fixtures/tracking")])
        File.write(File.join(dir, "test/fixtures/tracking/shipments.yml"), "one:\n  number: N1\n")
        File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  resources :parcels, only: :show\nend\n")
        File.write(File.join(dir, "app/controllers/parcels_controller.rb"), "class ParcelsController < ActionController::Base\n  def show = @code = params[:id]\nend\n")
        File.write(File.join(dir, "test/controllers/parcels_controller_test.rb"), "class ParcelsControllerTest < ActionController::TestCase\n  test \"it shows one\" do\n    get :show, params: { id: #{given} }\n  end\nend\n")
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        assert_equal typed, File.read(File.join(dir, "sig/sigfactory/parcels_controller.rbs")).match?(/^  @code: ::String$/), given
      end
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

  # A concern's method that only callbacks run asks the routes of their
  # actions alone. One that a page or another method names may run for any.
  def test_a_concern_s_callback_reads_what_the_routes_of_its_actions_give
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers/concerns"))
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  resources :stamps, only: %i[index show update]\n  resources :labels, only: %i[index show]\nend\n")
      { "stamp" => "", "label" => "    set_label\n" }.each do |name, more|
        File.write(File.join(dir, "app/controllers/concerns/#{name}_scoped.rb"), <<~APP)
          module #{name.capitalize}Scoped
            extend ActiveSupport::Concern

            included do
              before_action :set_#{name}, only: %i[show update]
            end

            private

            def set_#{name}
              @code = params[:id]
            end
          end
        APP
        File.write(File.join(dir, "app/controllers/#{name}s_controller.rb"), <<~APP)
          class #{name.capitalize}sController < ActionController::Base
            include #{name.capitalize}Scoped

            def index
          #{more}    head(:ok)
            end

            def show = head(:ok)
            def update = head(:ok)
          end
        APP
      end
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      assert_match(/@code: ::String$/, File.read(File.join(dir, "sig/sigfactory/stamp_scoped.rbs")))
      refute_match(/@code: ::String/, File.read(File.join(dir, "sig/sigfactory/label_scoped.rbs")))
    end
  end

  def test_indirect_invocations_prevent_separating_callback_definitions
    require "sigfactory/route_reach"
    reach = Sigfactory::RouteReach
    refute reach.indirect_callback?("def show = params[:id]")
    ["alias other lookup", "def index = send(name)", "def index = method(key).call", "def index = other.instance_exec {}", "def incomplete"].each do |text|
      assert reach.indirect_callback?(text), text
    end
    %w[to_enum enum_for send_action].each do |sender|
      text = %Q{def index = #{sender}(("look" + "up").to_sym).each {}}
      assert reach.indirect_callback?(text), text
    end
    assert reach.indirect_callback?("def index = [self, 1].reduce(key)")
    refute reach.indirect_callback?("def show = self.class.name")
    assert reach.indirect_callback?("def index = Relay.run(self)")
    assert reach.indirect_callback?("def index = tap { |c| Relay.run(c) }")
    first = "module A; included { before_action :lookup, only: :show }; private; def lookup = params[:id]; end"
    both = [first, first.sub("module A", "module B")]
    assert_empty reach.by_callback(["lookup"], both)
    assert_equal ["lookup"], reach.by_callback(["lookup"], both, separate: { "lookup" => 2 })
    relay = 'def run(controller) = controller.to_enum(("look" + "up").to_sym).each {}'
    assert_empty reach.by_callback(["lookup"], both, [relay], separate: { "lookup" => 2 })
    assert_empty reach.by_callback(["lookup"], [*both, relay], separate: { "lookup" => 2 })
    ["def index = lookup", "helper_method :lookup", "def lookup = super", "before_action :lookup if test?"].each do |more|
      assert_empty reach.by_callback(["lookup"], [*both, more], separate: { "lookup" => 2 }), more
    end
  end

  def test_private_callbacks_with_the_same_name_in_separate_controllers
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers/concerns"))
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  resources :stamps, :labels, only: %i[index show]\nend\n")
      %w[stamp label].each do |name|
        File.write(File.join(dir, "app/controllers/concerns/#{name}_scoped.rb"), <<~APP)
          module #{name.capitalize}Scoped
            extend ActiveSupport::Concern
            included do
              before_action :load_code#{name == "stamp" ? ", only: :show" : ""}
            end
            private
            def load_code
              @code = params[:id]
            end
          end
        APP
        File.write(File.join(dir, "app/controllers/#{name}s_controller.rb"), <<~APP)
          class #{name.capitalize}sController < ActionController::Base
            include #{name.capitalize}Scoped
            def index = head(:ok)
            def show = head(:ok)
          end
        APP
      end
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      assert_match(/@code: ::String$/, File.read(File.join(dir, "sig/sigfactory/stamp_scoped.rbs")))
      refute_match(/@code: ::String/, File.read(File.join(dir, "sig/sigfactory/label_scoped.rbs")))
    end
  end

  def test_the_methods_that_nothing_but_a_callback_runs
    found = ->(*texts) { Sigfactory::RouteReach.by_callback(["set_leaf"], ["module M\n  included { before_action :set_leaf, only: :show }\n  def set_leaf = 1\nend", *texts]) }
    ["", "class A\n  skip_before_action :set_leaf, :other\nend", "x = :reset_leaf", "<%= leaf %>"].each { assert_equal ["set_leaf"], found.(_1), _1 }
    ["def go = set_leaf", "class A\n  def set_leaf = super\nend", "send(:set_leaf)", "helper_method :set_leaf", "before_action :load, if: :set_leaf", "# set_leaf", "<%= controller.set_leaf %>",
     "Other.before_action :set_leaf", "before_action \"set_leaf\"", "before_action [:set_leaf]"].each { assert_empty found.(_1), _1 }
    # The booted app runs in one environment, so its list of actions says what
    # another runs only where the text writes the list out with no condition.
    ["class A\n  before_action :set_leaf, only: %i[show edit], if: :ready\nend", "class A\n  append_before_action :set_leaf, except: \"new\"\nend", "class A\n  before_action(-> { go }, only: LIST)\nend"].each do
      assert_equal ["set_leaf"], found.(_1), _1
    end
    ["class A\n  before_action :set_leaf, only: (Rails.env.development? ? :show : :new)\nend", "class A\n  before_action :set_leaf, only: SHOWN\nend", "class A\n  before_action :set_leaf unless Rails.env.development?\nend",
     "class A\n  before_action :set_leaf, **options\nend", "class A\n  unless Rails.env.test?\n    before_action :set_leaf, only: :new\n  end\nend", "class A\n  with_options(only: :new) { before_action :set_leaf }\nend",
     "class A\n  before_action :\"set_\#{name}\"\nend", "class A\n  names.each { before_action _1 }\nend", "class A\n  send(:before_action, name)\nend", "class A\n  set_callback :process_action, :before, name\nend"].each { assert_empty found.(_1), _1 }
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

  # A read of params in a form that no rule follows takes the contract away
  # from every controller. Then no file declares the interface that self of a
  # concern names, and a check must not find `params` missing there.
  def test_a_concern_keeps_params_where_the_contract_goes
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers/concerns"))
      File.write(File.join(dir, "config/routes.rb"), "Rails.application.routes.draw do\n  resources :parcels, only: :show\n  resources :stamps, only: %i[index show]\nend\n")
      File.write(File.join(dir, "app/controllers/concerns/finds_parcel.rb"), "module FindsParcel\n  def find_parcel\n    @parcel = params[:id]\n  end\nend\n")
      File.write(File.join(dir, "app/controllers/parcels_controller.rb"), <<~'APP')
        class ParcelsController < ActionController::Base
          include FindsParcel

          def show
            @code = params[:id]
            find_parcel
          end
        end
      APP
      File.write(File.join(dir, "app/controllers/stamps_controller.rb"), <<~'APP')
        class StampsController < ActionController::Base
          def index
            given = params
            @stamp = given[:id]
          end

          def show
            @code = params[:id]
          end
        end
      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      refute File.exist?(File.join(dir, "sig/sigfactory/_route_parameters.rbs"))
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      refute_match(/finds_parcel/, out + err)
    end
  end
end
