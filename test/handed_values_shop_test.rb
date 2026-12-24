# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# With SIGFACTORY_INTERFACES=1, a parameter that the app only hands to a
# method of Rails takes what that method asks of it, as the shipped contract
# actionpack/handed_values says. The classes here are invented; the shop
# boots with them.
class HandedValuesShopTest < Minitest::Test
  # brand runs the app's own block on its argument, so nothing is known of
  # what it asks, and order_path is defined again by a helper of the app.
  ROUTES = <<~RUBY
    Rails.application.routes.draw do
      resources :orders, only: :show
      resources :coupons, only: :show
      resources :parcels, only: :show
      direct(:brand) { |shop| "https://example.com/\#{shop.name}" }
    end
  RUBY
  HELPER = <<~RUBY
    module HandedHelper
      def clean(text) = sanitize(text)

      def slip(row) = tag.div(id: dom_id(row))

      def picture(file, options) = image_tag(file, options)

      def upload(field) = file_field_tag(field)

      def coupon_link(coupon) = coupon_path(coupon)

      def coupon_part(coupon, part) = coupon_url(coupon, anchor: part)

      def coupon_query(coupon, page) = coupon_path(coupon, page: page)

      def brand_link(shop) = brand_url(shop)

      def parcel_link(parcel) = parcel_path(parcel)

      def parcel_path(parcel) = "/parcels/\#{parcel.number}"
    end
  RUBY
  CONTROLLER = <<~RUBY
    class HandedController < ActionController::Base
      private

      def refuse(status) = render(plain: "No", status: status)

      def download(path) = send_file(path)
    end
  RUBY
  STARTS = <<~RUBY
    class HandedStart
      def self.found(token) = Customer.find_signed!(token)

      def self.called(token) = Customer.find_signed!(token)

      def self.right = called("a--b")

      def self.checked(token)
        verifier = ActiveSupport::MessageVerifier.new("key")
        verifier.verify(token)
      end
    end
  RUBY

  # A class of the app holds a sanitizer that asks nothing of the text, and
  # a model a verifier of the app's own.
  OWN = <<~RUBY
    Rails.application.config.after_initialize do
      ActionView::Base.safe_list_sanitizer = Class.new { def sanitize(text, *) = "clean" }.new
      Customer.signed_id_verifier = Class.new(ActiveSupport::MessageVerifier) { def verify(text, **) = 1 }.new("a")
    end
  RUBY

  def test_a_parameter_takes_what_the_method_of_rails_asks
    written do |dir|
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_empty facts.other_holders
      assert_includes facts.named_route_helpers, "coupon_path"
      assert_includes facts.route_helpers, "brand_url"
      refute_includes facts.named_route_helpers, "brand_url"

      # picture hands its file on to an asset path, which no row speaks of,
      # and page goes to the query of the address.
      assert_equal({ "clean" => "(::Sigfactory::_Needs_empty_p | false)? text", "slip" => "(::Class | ::Sigfactory::_Needs_to_model | ::Sigfactory::_Needs_to_key) row",
                     "picture" => "untyped file, ::Sigfactory::_Needs_symbolize_keys options", "upload" => "top field", "coupon_link" => "::Sigfactory::_Needs_to_param coupon",
                     "coupon_part" => "::Sigfactory::_Needs_to_param coupon, top part", "coupon_query" => "::Sigfactory::_Needs_to_param coupon, untyped page", "brand_link" => "untyped shop",
                     "parcel_link" => "::Sigfactory::_Needs_number parcel", "parcel_path" => "::Sigfactory::_Needs_number parcel" },
                   taken(dir, "handed_helper").slice(*HELPER.scan(/def (\w+)/).flatten))
      assert_equal({ "refuse" => "((::Symbol | ::_ToI) | false)? status", "download" => "(::String | ::_ToPath | ::_ToStr) path" },
                   taken(dir, "handed_controller").slice("refuse", "download"))
      signed = "::Sigfactory::_Needs_index_and_length_and_valid_encoding_p token"
      # The class goes nowhere, so the one call of called says what it takes.
      assert_equal({ "self.found" => signed, "self.called" => "::String token", "self.checked" => signed, "self.right" => "" }, taken(dir, "handed_start"))
      _status, after, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal "", after.lines.grep(/handed/).join
    end
  end

  def test_an_object_of_the_app_in_the_place_of_rails_takes_the_type_away
    written("config/initializers/own_holders.rb" => OWN) do |dir|
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_equal ["::ActionView::Helpers::SanitizeHelper#sanitize", "::ActiveRecord::SignedId::ClassMethods#find_signed!"], facts.other_holders
      assert_equal "untyped text", taken(dir, "handed_helper").fetch("clean")
      starts = taken(dir, "handed_start")
      assert_equal "untyped token", starts.fetch("self.found")
      assert_includes starts.fetch("self.checked"), "_Needs_index"
    end
  end

  private

  def written(more = {})
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "config/routes.rb" => ROUTES, "app/helpers/handed_helper.rb" => HELPER, "app/controllers/handed_controller.rb" => CONTROLLER,
        "app/models/handed_start.rb" => STARTS, **more }.each { |path, text| Probe.write(dir, path, text) }
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      kept = ENV.fetch("SIGFACTORY_INTERFACES", nil)
      ENV["SIGFACTORY_INTERFACES"] = "1"
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      yield dir
    ensure
      ENV["SIGFACTORY_INTERFACES"] = kept
    end
  end

  def taken(dir, name) = File.read(File.join(dir, "sig/sigfactory/#{name}.rbs")).scan(/def ([\w.!]+): \((.*?)\) \?\{/).to_h
end
