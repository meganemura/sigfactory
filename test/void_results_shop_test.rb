# frozen_string_literal: true

# What Workspace asks VoidResults on the booted shop: only the booted app
# says which methods are actions, and which names a library answers.
require "test_helper"

class VoidResultsShopTest < Minitest::Test
  FILES = {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :crates, only: %i[index show create update destroy]\n  resources :barrels, only: %i[create destroy]\n  get \"pallets\", to: \"pallets#index\"\nend\n",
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
    # What Rails runs and drops in other places than a symbol: a lambda, a
    # block, and a format of respond_to.
    "app/controllers/barrels_controller.rb" => <<~SRC,
      class BarrelsController < ActionController::Base
        rate_limit to: 10, within: 60, by: -> { counted }, with: -> { slow_down }
        before_action { note_it }

        def create
          respond_to do |format|
            format.html { refused }
            format.json { head :ok }
          end
          return stopped if params[:stopped]

          "done"
        end

        def destroy
          params[:a].destroy.to_s
          params[:a]
        end

        private

        def slow_down = params[:a]
        def counted = params[:a]
        def note_it = params[:a]
        def refused = params[:a]
        def stopped = nil || params[:a]
      end
    SRC
    # Below, a body that gives a type. The one above it is void beside it,
    # unless the one below reads what it gives.
    "app/controllers/boxes_controller.rb" => "class BoxesController < CratesController\n  def destroy = 1\n\n  private\n\n  def packed = 1\n  def weighed = super.nil?\nend\n",
    # What the queue runs of a job, and Action Cable of a channel: the
    # value of the second job, and of `asked`, is read.
    "app/jobs/pack_job.rb" => "class PackJob < ActiveJob::Base\n  def perform(id) = Rails.logger.info(id)\n  def self.go = CountJob.perform_now(1).to_s\nend\n",
    "app/jobs/count_job.rb" => "class CountJob < ActiveJob::Base\n  def perform(id) = Rails.logger.info(id)\nend\n",
    "app/channels/pack_channel.rb" => <<~SRC,
      class PackChannel < ActionCable::Channel::Base
        on_subscribe :present
        def subscribed = Rails.logger.info("a")
        def shout(data) = Rails.logger.info(data)
        def asked = Rails.logger.info("b")
        def read = asked.to_s

        private

        def present = Rails.logger.info("c")
        def aside = Rails.logger.info("d")
      end
    SRC
    # A module that code puts ahead of a channel, and one that a channel
    # holds: what they give is dropped too, but for the one that is read.
    "app/channels/sealed.rb" => "module Sealed\n  def subscribed\n    params[:sealed] ? reject : super\n  end\nend\n",
    "app/channels/counted.rb" => "module Counted\n  def unsubscribed = Rails.logger.info(\"a\")\n  def weigh(data) = Rails.logger.info(data)\n  def told = weigh(1).to_s\nend\n",
    "app/channels/seal_channel.rb" => "class SealChannel < ActionCable::Channel::Base\n  include Counted\n  def subscribed = Rails.logger.info(\"a\")\nend\n",
    "config/initializers/sealed.rb" => "Rails.application.config.to_prepare { SealChannel.prepend(Sealed) }\n",
    "app/channels/pack_connection.rb" => "class PackConnection < ActionCable::Connection::Base\n  def connect = Rails.logger.info(\"a\")\n  def disconnect = Rails.logger.info(\"b\")\n  def again = disconnect.to_s\nend\n",
    # What a class runs of a concern's class methods in its body.
    "app/controllers/concerns/opened.rb" => "module Opened\n  extend ActiveSupport::Concern\nend\n",
    "app/controllers/concerns/opened/class_methods.rb" => <<~SRC,
      module Opened::ClassMethods
        def allow_all(**options) = skip_before_action(:refuse_all, raise: false, **options)
        def allow_told(**options) = skip_before_action(:refuse_all, raise: false, **options)
        def allow_none(**options) = skip_before_action(:refuse_all, raise: false, **options)
        # Active Support calls it on any object, a class included.
        def as_json(*) = JSON.parse("[1]")
      end
    SRC
    "app/controllers/doors_controller.rb" => "class DoorsController < ActionController::Base\n  include Opened\n  allow_all only: :show\n  as_json\n  TOLD = allow_told.to_s\n  def show = head(:ok)\nend\n",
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
    "crates_controller" => %w[create destroy kept load_crate packed refuse show timed], "barrels_controller" => %w[create destroy note_it refused slow_down stopped], "crate" => %w[right tell], "opened/class_methods" => %w[allow_all], "pallets_controller" => [], "boxes_controller" => [], "keyed" => %w[aside], "parcel_text" => [],
    "pack_job" => %w[perform], "count_job" => [], "pack_channel" => %w[present shout subscribed],
    "sealed" => %w[subscribed], "counted" => %w[told unsubscribed], "seal_channel" => %w[subscribed], "pack_connection" => %w[connect]
  }.freeze

  def test_the_methods_whose_value_nobody_reads_are_void
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.write(File.join(root, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(root, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\"\nrequire \"active_job/railtie\"\nrequire \"action_cable/engine\""))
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
