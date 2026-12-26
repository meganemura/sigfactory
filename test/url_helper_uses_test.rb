# frozen_string_literal: true

require "test_helper"
require "sigfactory/rails/url_helper_uses"

# UrlHelperUses says where a text may change what the module of the
# application's route helpers answers. It lists the uses that only read.
class UrlHelperUsesTest < Minitest::Test
  HELPERS = "Rails.application.routes.url_helpers"

  def place(text) = Sigfactory::UrlHelperUses.place({ "app/a.rb" => text })

  def test_a_call_of_a_helper_and_an_include_read
    ["#{HELPERS}.order_path(1)", "#{HELPERS}.order_url(1, host: \"example.test\")", "#{HELPERS}&.order_path", "#{HELPERS}.url_for(only_path: true)", "#{HELPERS}.polymorphic_path(order)", "#{HELPERS}.respond_to?(:order_path)",
     "class Page\n  include #{HELPERS}\nend", "class Page\n  extend #{HELPERS}\n  include Rows, #{HELPERS}\nend", "class Page\n  def routes = [1]\n  def named = @named\nend",
     "class Page\n  def order_path(order) = #{HELPERS}.order_path(order)\nend"].each { |text| assert_nil place(text), text }
  end

  def test_every_other_use_counts
    ["#{HELPERS}.define_singleton_method(:order_path) { 7 }", "#{HELPERS}.extend(Loud)", "#{HELPERS}.singleton_class.prepend(Loud)", "#{HELPERS}.module_eval { def self.order_path = 7 }",
     "helpers = #{HELPERS}\nhelpers.extend(Loud)", "def helpers = #{HELPERS}", "loud(#{HELPERS})", "def #{HELPERS}.order_path = 7", "page.include(#{HELPERS})", "include(kept = #{HELPERS})",
     "#{HELPERS}.send(:define_method, :order_path) { 7 }", "delegate :order_path, to: \"Rails.application.routes.url_helpers\"\nRails.application.routes.send(:url_helpers)",
     "Rails.application.routes.public_send(\"url_helpers\").extend(Loud)", "Rails.application.routes.method(:\"url_\\x68elpers\")", "def url_helpers = Loud",
     "Rails.application.routes.named_routes.path_helpers_module.define_method(:order_path) { 7 }", "Rails.application.routes.named_routes = mine",
     "Rails.application.instance_variable_set(:@routes, mine)", "Rails.application.instance_eval { @routes = mine }", "routes.instance_variable_set(\"@url_helpers_with_paths\", mine)",
     "config.route_set_class = Mine", "config.route_set_class ||= Mine", "config.route_set_class, other = Mine, 1", "@routes, other = 1, 2"].each { |text| assert place(text), text }
  end

  # The block of such a route runs with the module as self.
  def test_the_block_of_a_drawn_route
    ["direct(:home) { \"https://example.test\" }", "direct :shelf do |shelf, options|\n  route_for(:rooms, shelf.room, options.merge(at: shelf.id))\nend", "resolve(\"Basket\") { |basket| basket.open? ? [:basket] : raise(\"no\") }",
     "direct(:own) { self.order_path(1) }", "logs.direct { extend(Loud) }", "direct(:home) { { controller: \"pages\", action: \"home\" } }"].each { |text| assert_nil place(text), text }
    ["define_singleton_method(:order_path) { 7 }", "extend(Loud)", "singleton_class.prepend(Loud)", "self.extend(Loud)", "def self.order_path = 7", "def order_path = 7", "@url_helpers = 7",
     "send(:extend, Loud)", "change(self)", "helpers = self", "[1].each { extend(Loud) }", "swap!"].each do |body|
      assert place("direct(:home) { #{body}; \"/x\" }"), body
      assert place("resolve(\"Basket\") do |basket|\n  #{body}\n  basket\nend"), body
    end
    assert place("direct(:home, &handler)")
  end

  def test_the_first_place_by_path
    texts = { "b.rb" => "\n#{HELPERS}.extend(Loud)", "a.rb" => "1\n2\nloud(#{HELPERS})" }
    assert_equal "a.rb:3", Sigfactory::UrlHelperUses.place(texts)
  end
end
