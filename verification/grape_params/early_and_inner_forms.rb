# Code that reads `params` before the check (a helper called from `before`,
# `rescue_from`, `finally`), and a write inside a value that was read.
# Run as request_forms.rb says.
require "grape"
require "rack/mock"
require "json"
show = ->(v) { { class: v.class.name, value: v.inspect[0, 40] } }
a = Class.new(Grape::API) do
  format :json
  helpers { def seen = { class: params[:id].class.name, value: params[:id].inspect } }
  namespace :early do
    before { @early = seen }
    params { requires :id, type: Integer }
    get("helper") { { before: @early, block: seen } }
  end
  namespace :rescued do
    rescue_from(Grape::Exceptions::ValidationErrors) { |_e| error!({ in_rescue: (params[:id].class.name rescue $!.class.name) }, 400) }
    params { requires :id, type: Integer }
    get("x") { show.(params[:id]) }
  end
  namespace :finally_ do
    finally { $late = params[:id].class.name rescue $late = $!.class.name }
    params { requires :id, type: Integer }
    get("x") { show.(params[:id]) }
  end
  params { requires :tags, type: Array[String] }
  post("push") { params[:tags] << 1; show.(params[:tags]) }
  params { requires :tags, type: Array[String] }
  post("elem") { params[:tags].first << "x"; params[:tags].map!(&:to_sym); show.(params[:tags]) }
  params { requires :note, type: String }
  post("replace") { params[:note].replace("z"); show.(params[:note]) }
  params { optional :page, type: Integer, default: 1 }
  post("default") { show.(params[:page]) }
  params { requires :id, type: Integer }
  get("values") { params.values.class.name + " " + params.each_value.to_a.map { _1.class.name }.join(",") }
end
ask = ->(m, path, **o) { r = Rack::MockRequest.new(a).request(m, path, **o); "#{r.status} #{r.body[0, 170]}" rescue "#{$!.class}: #{$!.message[0, 80]}" }
j = { "CONTENT_TYPE" => "application/json" }
puts "grape #{Grape::VERSION}"
puts "helper called from before   #{ask.("GET", "/early/helper?id=5")}"
puts "rescue_from, id=x           #{ask.("GET", "/rescued/x?id=x")}"
ask.("GET", "/finally_/x?id=x"); puts "finally after a refusal     #{$late.inspect}"
puts "Array[String] << 1          #{ask.("POST", "/push", input: '{"tags":["a"]}', **j)}"
puts "Array[String] map!          #{ask.("POST", "/elem", input: '{"tags":["a"]}', **j)}"
puts "String replace              #{ask.("POST", "/replace", input: '{"note":"a"}', **j)}"
puts "default 1, JSON null        #{ask.("POST", "/default", input: '{"page":null}', **j)}"
puts "default 1, JSON \"\"          #{ask.("POST", "/default", input: '{"page":""}', **j)}"
