# frozen_string_literal: true
# A booted app: what a route helper called on the application's url_helpers
# gives, with direct helpers whose blocks give values of every kind.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "config/routes.rb" => <<~ROUTES, "app/models/signpost.rb" => <<~RUBY } }.freeze
  Rails.application.routes.draw do
    default_url_options host: "example.test"
    resources :orders, only: :show
    direct(:text) { "https://example.test/a" }
    direct(:options) { { controller: "orders", action: "show", id: 7 } }
    direct(:symbol) { :text }
    direct(:list) { [:text] }
  end
ROUTES
  class Signpost
    def path = Rails.application.routes.url_helpers.order_path(7)
    def url = Rails.application.routes.url_helpers.order_url(7, format: :json)
    def direct_text = Rails.application.routes.url_helpers.text_path
    def direct_options = Rails.application.routes.url_helpers.options_url
    def direct_symbol = Rails.application.routes.url_helpers.symbol_url
    def direct_list = Rails.application.routes.url_helpers.list_url
    def cut = Rails.application.routes.url_helpers.order_path(7).delete_prefix("/")
    def with_paths = Rails.application.routes.url_helpers(true).order_path(7)
    def without_paths = Rails.application.routes.url_helpers(false).respond_to?(:order_path)
    def polymorphic = Rails.application.routes.url_helpers.polymorphic_path([:rails, :info])
    def options = Rails.application.routes.url_helpers.url_options
  end
RUBY
CASES = [
  ["LV url path", nil, "\"/orders/7\"", "Signpost#path"],
  ["LV url url", nil, "\"http://example.test/orders/7.json\"", "Signpost#url"],
  ["LV url direct text", nil, "\"/a\"", "Signpost#direct_text"],
  ["LV url direct options", nil, "\"http://example.test/orders/7\"", "Signpost#direct_options"],
  ["LV url direct symbol", nil, "\"https://example.test/a\"", "Signpost#direct_symbol"],
  ["LV url direct list", nil, "\"https://example.test/a\"", "Signpost#direct_list"],
  ["LV url cut", nil, "\"orders/7\"", "Signpost#cut"],
  ["LV url with paths", nil, "\"/orders/7\"", "Signpost#with_paths"],
  ["LV url without paths", nil, "false", "Signpost#without_paths"],
  ["LV url polymorphic", nil, "\"/rails/info\"", "Signpost#polymorphic"],
  ["LV url options", nil, "{}", "Signpost#options"]
].freeze
