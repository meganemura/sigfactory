# Reads that give the params object itself back, what `env` holds of the endpoint,
# and a block that is also run on another object. Run as request_forms.rb says.
require "grape"
require "rack/mock"
require "json"
show = ->(v) { { class: v.class.name, value: v.inspect[0, 40] } }
blk = proc { show.(params[:id]) }
a = Class.new(Grape::API) do
  format :json
  params { requires :id, type: Integer }
  get("itself") { params.itself[:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("tap") { params.tap { |p| p[:id] = "s" }; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("nested_under") { params.nested_under_indifferent_access[:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("slice") { params.slice(:id)[:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("grape_request") { (env["grape.request"] || request).params[:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("env_keys") { env.keys.grep(/grape|api\./) }
  params { requires :id, type: Integer }
  get("env_values") { env.select { |_, v| v.equal?(params) || v.equal?(self) || v.equal?(request) }.keys }
  params { requires :id, type: Integer }
  get("shared", &blk)
  params { requires :h, type: Hash }
  get("inner") { params[:h][:x] = 1; params.dig(:h, :x).class.name }
end
ask = ->(m, path) { r = Rack::MockRequest.new(a).request(m, path); "#{r.status} #{r.body[0, 150]}" rescue "#{$!.class}: #{$!.message[0, 80]}" }
puts "grape #{Grape::VERSION}"
%w[itself tap nested_under slice grape_request env_keys env_values shared].each { puts "#{_1.ljust(16)} #{ask.("GET", "/#{_1}?id=5")}" }
puts "HEAD shared      #{ask.("HEAD", "/shared?id=x")}"
puts "the block, run on another object: #{(Struct.new(:params).new({ id: "s" }).instance_exec(&blk) rescue $!.class).inspect}"
