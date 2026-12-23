# frozen_string_literal: true

# What `Rails.application.routes.url_helpers` and the helpers of a controller
# give in a booted app: the methods of the module of the routes, the class of
# what `direct` gives for each kind of value its block may give, and where the
# helpers of a controller class differ from those of an instance.
#
#   RAILS_ENV=test bin/rails runner links.rb    # in a booted copy of the shop
#
# link_uses/ holds right code that uses both, for app/models of that copy.
Rails.application.reload_routes_unless_loaded rescue nil
h = Rails.application.routes.url_helpers
puts "set #{Rails.application.routes.class} #{Rails.application.routes.method(:url_helpers).owner} same=#{h.equal?(Rails.application.routes.url_helpers)} true=#{h.equal?(Rails.application.routes.url_helpers(true))} one=#{h.equal?(Rails.application.routes.url_helpers(1))} nil=#{h.equal?(Rails.application.routes.url_helpers(nil))}"
puts "own #{(h.public_methods(true) - Module.new.public_methods(true)).sort.inspect}"
puts "owners #{h.method(:order_path).owner.equal?(Rails.application.routes.named_routes.path_helpers_module)} #{h.method(:order_url).owner.equal?(Rails.application.routes.named_routes.url_helpers_module)}"
card = Class.new { extend ActiveModel::Naming; def self.name = "Card"; def to_model = self; def persisted? = true; def to_param = "7"; def model_name = self.class.model_name }.new
FORMS = { "a String" => -> { "http://a.b/c" }, "a Hash" => -> { { controller: "cards", action: "show", id: 1 } }, "a Symbol" => -> { :root }, "a class" => -> { Card rescue nil }, "an Array" => -> { [:card, id: 1] }, "a model" => -> { card }, "nil" => -> { nil }, "a number" => -> { 5 }, "a URI" => -> { URI("http://a.b") }, "a SafeBuffer" => -> { "http://a.b/c".html_safe }, "Parameters" => -> { ActionController::Parameters.new(controller: "cards", action: "show", id: 1).permit! }, "an own String" => -> { Class.new(String).new("http://a.b/c") } }
Rails.application.routes.default_url_options[:host] = "a.b"
Rails.application.routes.disable_clear_and_finalize = true
FORMS.each_with_index { |(name, run), i| Rails.application.routes.draw { direct(:"form#{i}") { instance_exec(&run) } } }
FORMS.each_with_index do |(name, _), i|
  %w[path url].each { |k| v = (h.public_send("form#{i}_#{k}") rescue $!); puts "direct #{name} #{k} #{v.is_a?(Exception) ? "raises #{v.class}" : "#{v.class} #{v.is_a?(String)}"}" }
end
{ "polymorphic_path" => -> { h.polymorphic_path(card) }, "order_path" => -> { h.order_path(1) }, "order_path params" => -> { h.order_path(1, a: 2) }, "order_url" => -> { h.order_url(1, host: "x.y") }, "a param that is safe" => -> { h.order_path("1".html_safe) }, "url_for" => -> { h.url_for(controller: "cards", action: "show", id: 1) }, "url_for a String" => -> { h.url_for("a") }, "url_for nil" => -> { h.url_for(nil) }, "url_options" => -> { h.url_options }, "route_for" => -> { h.route_for(:order, 1) }, "full_url_for" => -> { h.full_url_for(controller: "cards", action: "show", id: 1) } }.each { |n, r| v = (r.call rescue $!); puts "call #{n}: #{v.class} #{v.inspect[0, 60]}" }
proxy = ApplicationController.helpers
puts "proxy #{proxy.class} #{proxy.class.ancestors.first(3)} is view: #{proxy.is_a?(ActionView::Base)}"
real = ApplicationController.new.tap { |c| c.request = ActionDispatch::TestRequest.create }.helpers
puts "real #{real.class} #{real.class.superclass}"
only = (real.public_methods(true) - proxy.public_methods(true)).sort
puts "only the instance's: #{only.size} #{only.first(40)}"
puts "only the class's: #{(proxy.public_methods(true) - real.public_methods(true)).sort.first(10)}"
%i[controller request params session flash cookies action_name controller_name controller_path headers response alert notice protect_against_forgery? form_authenticity_token content_security_policy_nonce assigns lookup_context view_renderer output_buffer current_template config url_options].each { |n| a, b = [proxy, real].map { |o| (v = o.public_send(n); v.class) rescue "raises #{$!.class}" }; puts "  #{n}: class #{a}, instance #{b}" }
