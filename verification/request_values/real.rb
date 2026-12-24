# frozen_string_literal: true

# GEMS=<folder of unpacked gems> bin/rails runner real.rb, in a copy of the
# fixture shop with its schema: the value each form hands over, for real
# requests. rails_param and stronger_parameters are read from GEMS.
$LOAD_PATH.unshift *Dir["#{ENV.fetch("GEMS")}/{graphql,fiber-storage}-*/lib"], "#{ENV.fetch("GEMS")}/rails_param-1.3.1/lib", "#{ENV.fetch("GEMS")}/apollo_upload_server-2.1.8/lib", "#{ENV.fetch("GEMS")}/stronger_parameters-2.25.0/lib"
require_relative "forms"
ActionController::Base.allow_forgery_protection = false
class Desk0; class << self; attr_accessor :seen; end; def weigh(v) = (Desk0.seen = v); end
class Base0 < ActionController::Base
  def fill(o) = o[:placed_on] = Date.current
end
R = Rails.application.routes
def run(prepare, path: "/x?order[note]=a&order[b]=1", read: "params[:order][:placed_on]", method: :get, route: nil, pre: "", **opts)
  Desk0.seen = :never
  k = Class.new(Base0) { class_eval("#{pre}\nbefore_action { #{prepare}\n nil }\ndef show\n Desk0.new.weigh(#{read})\n render plain: 'x'\nend\ndef self.name = 'X0Controller'") }
  Object.send(:remove_const, :X0Controller) if Object.const_defined?(:X0Controller, false)
  Object.const_set(:X0Controller, k)
  R.draw { route ? instance_exec(&route) : match("x", to: "x0#show", via: :all) }
  s = ActionDispatch::Integration::Session.new(Rails.application); s.host! "localhost"
  s.public_send(method, path, **opts)
  Desk0.seen.equal?(:never) ? "not run #{s.response.status} #{s.response.body[/<h1>.*|exception_message.*|.{0,150}/m].to_s[0,150]}" : "#{Desk0.seen.class} #{Desk0.seen.inspect[0,60]}"
rescue Exception => e
  "ERR #{e.class} #{e.message[0,150]}"
end
out = {}
FORMS.each do |n, t|
  read = n =~ /transform|string/ ? "params[:order][:note]" : (n =~ /request.params write|rack|/ && t =~ /"order"\] = Date|order: Date/ ? "params[:order]" : "params[:order][:placed_on]")
  post = n =~ /POST|rack/
  out[n] = post ? run(t, path: "/x", method: :post, params: { order: { note: "a" } }, read:) : run(t, read:)
end
# the query hash written before params is first read
out["query written in middleware"] = begin
  run("", read: "params[:order]", pre: "def self.dispatch(n, req, res) = (req.query_parameters[:order] = Date.current; super)")
end
require "rails_param"
ActionController::Base.include(RailsParam) rescue 0
out["gem rails_param Date"] = run("param! :order, Date", path: "/x?order=2026-01-02", read: "params[:order]")
out["gem rails_param BigDecimal"] = run("param! :order, BigDecimal", path: "/x?order=1.5", read: "params[:order]")
out["gem rails_param nested"] = run("param!(:order, Hash) { |o| o.param! :placed_on, Date }", path: "/x?order[placed_on]=2026-01-02")
out["gem rails_param transform"] = run("param! :order, String, transform: :to_sym", path: "/x?order=a", read: "params[:order]")
out["route default symbol"] = run("", path: "/x", read: "params[:kind]", route: -> { get "x", to: "x0#show", kind: :big })
out["route default in scope"] = run("", path: "/x", read: "params[:kind]", route: -> { defaults(kind: 1..2) { get "x", to: "x0#show" } })
out["route action symbol"] = run("", path: "/x", read: "params[:action]", route: -> { get "x", controller: :x0, action: :show })
out["format"] = run("", path: "/x", read: "params[:format]", route: -> { get "x", to: "x0#show", format: :json })
out["json big"] = run("", method: :post, path: "/x", params: '{"order":1e400}', headers: { "CONTENT_TYPE" => "application/json" }, read: "params[:order]")
out["json root"] = run("", method: :post, path: "/x", params: '[1,{"a":2}]', headers: { "CONTENT_TYPE" => "application/json" }, read: "params[:_json]")
out["query nil"] = run("", path: "/x?order", read: "params[:order]")
out["services: merged copy"] = begin
  pr = "def held(params) = Desk0.new.weigh(params[:user])"
  run("", path: "/x?order[note]=a", read: "(params.require(:order).permit(:note).merge(user: Object).then { |params| params[:user] })", pre: pr)
end
out["a local named params"] = run("", read: "(params = self.params.permit!.merge(user: Date.current); params[:user])")
out["Parameters.new"] = run("", read: "ActionController::Parameters.new(user: Date.current)[:user]")
Mime::Type.register "application/x-pack", :pack0 rescue 0
out["param_encoding"] = run("", read: "params[:order]", path: "/x?order=%FF", pre: "param_encoding :show, :order, Encoding::BINARY")
out["wrapped"] = run("", method: :post, path: "/x", params: '{"note":"a"}', headers: { "CONTENT_TYPE" => "application/json" }, read: "params[:x0]", pre: "wrap_parameters :x0, format: [:json]")
def file = Rack::Test::UploadedFile.new(__FILE__)
f = file
out["file"] = run("", method: :post, path: "/x", params: { order: { file: f } }, read: "params[:order][:file]")
ActiveSupport.parse_json_times = true
out["parse_json_times"] = run("", method: :post, path: "/x", params: '{"order":"2026-01-02"}', headers: { "CONTENT_TYPE" => "application/json" }, read: "params[:order]")
out.each { |k, v| puts "#{k.ljust(28)} #{v}" }
