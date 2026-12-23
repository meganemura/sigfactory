class LinkUses
  def self.links = Rails.application.routes.url_helpers
  def self.direct = Rails.application.routes.url_helpers.order_path(1)
  def self.with_block = Rails.application.routes.url_helpers.tap { |one| one.order_path(1) }.order_url(1, host: "a.b")
  def self.by_send = Rails.application.routes.url_helpers.public_send(:order_path, 1)
  def self.by_name(name) = Rails.application.routes.url_helpers.public_send("#{name}_path", 1)
  def self.asked = Rails.application.routes.url_helpers.respond_to?(:order_path)
  def self.options = Rails.application.routes.url_helpers.url_options
  def self.optimized = Rails.application.routes.url_helpers.optimize_routes_generation?
  def self.for_hash = Rails.application.routes.url_helpers.url_for(controller: "cards", action: "show", id: 1, only_path: true)
  def self.poly(card) = Rails.application.routes.url_helpers.polymorphic_path(card)
  def self.route = Rails.application.routes.url_helpers.route_for(:order, 1, only_path: true)
  def self.methods_of = Rails.application.routes.url_helpers.instance_methods.size
  def self.set = Rails.application.routes.url_helpers._routes
  def self.kind = Rails.application.routes.url_helpers.is_a?(Module)
  def self.with_paths = Rails.application.routes.url_helpers(true).order_path(1)
  def self.no_paths = Rails.application.routes.url_helpers(false).order_url(1, host: "a.b")
  def self.block_pass = [1, 2].map { Rails.application.routes.url_helpers.order_path(_1) }
  def self.map_method = [1, 2].map(&Rails.application.routes.url_helpers.method(:order_path))
  def self.joined = "https://a.b" + Rails.application.routes.url_helpers.order_path(1)
  def self.recognized = Rails.application.routes.recognize_path("/orders/1")[:controller]
  def self.named = Rails.application.routes.named_routes.names
  def self.host = Rails.application.routes.default_url_options[:host]
  def self.set_host = Rails.application.routes.default_url_options = { host: "a.b" }
  def self.all = Rails.application.routes.routes.map(&:name)
  def self.lazy = Rails.application.routes.class.name
  def self.drawn = Rails.application.routes.draw { get "/zed", to: "cards#show", as: :zed }
  def self.owner = Rails.application.routes.url_helpers.method(:order_path).owner
  def self.memo = @memo ||= Rails.application.routes.url_helpers
  delegate :order_path, to: "Rails.application.routes.url_helpers"
  def link = order_path(1)
end
class LinkUser
  include Rails.application.routes.url_helpers
  extend Rails.application.routes.url_helpers
  def one = order_path(1)
  def self.one = order_path(1)
end
class LinkMade
  def self.default_url_options = { host: "a.b" }
  def self.make = Class.new { include Rails.application.routes.url_helpers }.new.order_path(1)
end
class LinkModule
  URLS = Rails.application.routes.url_helpers
  class << self
    include Rails.application.routes.url_helpers
    def go = [URLS.order_path(1), order_path(1)]
  end
  def method_missing(name, *args) = URLS.respond_to?(name) ? URLS.public_send(name, *args) : super
  def respond_to_missing?(name, all = false) = URLS.respond_to?(name, all) || super
end
