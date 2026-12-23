# frozen_string_literal: true

# What Workspace asks VoidResults on the booted shop: only the booted app
# says which methods are actions, and which names a library answers.
require "test_helper"

class VoidResultsShopTest < Minitest::Test
  FILES = {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :crates, only: %i[index show create update destroy]\n  get \"pallets\", to: \"pallets#index\"\nend\n",
    "app/controllers/crates_controller.rb" => <<~SRC,
      class CratesController < ActionController::Base
        before_action :load_crate, if: :wanted?, only: :show
        around_action :timed, only: :create
        around_action :kept, only: :update
        rescue_from ArgumentError, with: :refuse
        before_action :packed, :weighed

        def index = params[:a]
        def show = params[:a]
        def create = params[:a]
        def update = params[:a]

        def destroy
          done = helper_value
          render plain: done.to_s
        end

        private

        def load_crate = params[:a]
        def wanted? = params[:id]
        def refuse = params[:a]
        def helper_value = params[:a]
        def packed = params[:a]
        def weighed = params[:a]

        def timed
          yield
          params[:a]
        end

        def kept
          given = yield
          logger.info(given)
        end
      end
    SRC
    # A module has no library class above it, but the class that holds it has
    # one, and Rails reads the value there. No class is known to hold the
    # last one.
    "app/controllers/concerns/keyed.rb" => <<~SRC,
      module Keyed
        extend ActiveSupport::Concern
        def combined_fragment_cache_key(key) = super
        def aside = params[:b]
      end
    SRC
    "app/controllers/keys_controller.rb" => "class KeysController < DeskController\n  include Keyed\n  def run\n    aside\n    nil\n  end\nend\n",
    "app/controllers/desk_controller.rb" => "class DeskController < ActionController::Base\nend\n",
    "app/models/parcel_text.rb" => "module ParcelText\n  def log(text) = Rails.logger.then { |one| one.info(text) }\nend\n",    # An action of the parent's that one below reads. Its own action has the
    # same name, so it stays too.
    "app/controllers/pallets_controller.rb" => "class PalletsController < CratesController\n  def index\n    given = super\n    logger.info(given)\n  end\nend\n",
    # Below, a body that gives a type. The one above it is void beside it,
    # unless the one below reads what it gives.
    "app/controllers/boxes_controller.rb" => "class BoxesController < CratesController\n  def destroy = 1\n\n  private\n\n  def packed = 1\n  def weighed = super.nil?\nend\n",
    "app/models/crate.rb" => <<~SRC
      class Crate < ApplicationRecord
        self.table_name = "orders"
        after_save :tell, :told
        validate :right
        def tell = logger.info("a")
        def told = logger.info("b")
        def right = logger.info("c")
        def write(text) = logger.info(text)
        def reload(*) = logger.info("d")
        def go
          write("a")
          told.to_s
          reload
          nil
        end
      end
    SRC
  }.freeze
  VOID = {
    "crates_controller" => %w[create destroy kept load_crate packed refuse show timed], "crate" => %w[right tell], "pallets_controller" => [], "boxes_controller" => [], "keyed" => %w[aside], "parcel_text" => []
  }.freeze

  def test_the_methods_whose_value_nobody_reads_are_void
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.write(File.join(root, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(root, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FILES.each { |path, text| Probe.write(root, path, text) }
      out = +""
      assert_equal VOID, voids(root, out)
      assert_match(/^wrote void for \d+ methods whose value no call by name reads$/, out)
    end
  end

  def voids(root, said = +"")
    status, out, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, status, out + err
    said << out << err
    VOID.to_h { |name, _| [name, File.read(File.join(root, "sig/sigfactory/#{name}.rbs")).scan(/^\s*(?:private )?def (\S+): .* -> void$/).flatten.sort & FILES.fetch(FILES.keys.find { _1.end_with?("/#{name}.rb") }).scan(/def (\w+)/).flatten] }
  end
end
