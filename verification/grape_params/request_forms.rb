# Forms against the rule on paper for `params[:key]` in a Grape endpoint.
# Each endpoint declares `id` as an Integer in a root scope, and its block
# gives back the class of what it reads. Run with a Grape of your choice:
#
#   GEM_PATH=<gems> ruby forms.rb
require "grape"
require "rack/mock"
require "json"

def api(&body)
  Class.new(Grape::API) do
    format :json
    class_eval(&body)
  end
end

def ask(app, method, path, **opts)
  r = Rack::MockRequest.new(app).request(method, path, **opts)
  "#{r.status} #{r.body[0, 90]}"
rescue => e
  "#{e.class}: #{e.message[0, 70]}"
end

show = ->(v) { { class: v.class.name, value: v.inspect[0, 40] } }
rows = []

# W: a write between the check and the read, with `params` used only as the rule allows
a = api do
  params { requires :id, type: Integer }
  get("env_key") { env["grape.request.params"][:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("request_params") { request.params[:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("ivar") { @params[:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("endpoint_from_env") { env["api.endpoint"].params[:id] = "s"; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("default_value") { params.default = "s"; show.(params[:other]) }
  params { requires :id, type: Integer }
  get("by_identity") { params.compare_by_identity; show.(params[:id]) }
  params { requires :id, type: Integer }
  get("rack_request") { Rack::Request.new(env).params; show.(params[:id]) }
end
%w[env_key request_params ivar endpoint_from_env default_value by_identity rack_request].each { rows << ["W #{_1}", ask(a, "GET", "/#{_1}?id=5")] }

# N: when nil is said to go
n = api do
  params { optional :page, type: Integer, default: 1 }
  get("default") { show.(params[:page]) }
  params { requires :id, type: Integer, allow_blank: false }
  get("blank") { show.(params[:id]) }
  params { requires :id, type: Integer }
  get("seg/:id") { show.(params[:id]) }
  params { requires :name, type: String }
  get("str/:name") { show.(params[:name]) }
  params { requires :id, type: Integer }
  get("loose/:id", requirements: { id: /.*/ }) { show.(params[:id]) }
end
rows << ["N1 default, page=", ask(n, "GET", "/default?page=")]
rows << ["N1 default, JSON null", ask(n, "POST", "/default", method: "GET", input: '{"page":null}', "CONTENT_TYPE" => "application/json")]
rows << ["N1 default, missing", ask(n, "GET", "/default")]
rows << ["N2 allow_blank false, id=", ask(n, "GET", "/blank?id=")]
rows << ["N2 allow_blank false, id=0", ask(n, "GET", "/blank?id=0")]
rows << ["N3 segment %20", ask(n, "GET", "/seg/%20")]
rows << ["N3 segment +", ask(n, "GET", "/seg/+")]
rows << ["N3 segment 5.json", ask(n, "GET", "/seg/5.json")]
rows << ["N3 segment 5, query id=", ask(n, "GET", "/seg/5?id=")]
rows << ["N3 String segment %20", ask(n, "GET", "/str/%20")]
rows << ["N3 loose segment, empty", ask(n, "GET", "/loose/")]
rows << ["N3 loose segment, %20", ask(n, "GET", "/loose/%20")]

# D: a request that reaches the block with another value
d = api do
  params { requires :id, type: Integer }
  post("body") { show.(params[:id]) }
  params { requires :id, type: Integer, as: :ident }
  get("renamed") { { id: show.(params[:id]), ident: show.(params[:ident]) } }
  params { requires :note, type: String }
  post("str") { show.(params[:note]) }
  params { requires :tags, type: Array[String] }
  post("strs") { show.(params[:tags]) }
  params { requires :ids, type: Array[Integer] }
  post("ints") { show.(params[:ids]) }
  params { requires :h, type: Hash }
  post("hash") { show.(params[:h]) }
end
j = ->(path, body) { ask(d, "POST", path, input: body, "CONTENT_TYPE" => "application/json") }
rows << ["D Integer, JSON 1.5", j.("/body", '{"id":1.5}')]
rows << ["D Integer, JSON true", j.("/body", '{"id":true}')]
rows << ["D Integer, JSON [1]", j.("/body", '{"id":[1]}')]
rows << ["D Integer, id[]=1", ask(d, "POST", "/body?id[]=1")]
rows << ["D as:, id=5", ask(d, "GET", "/renamed?id=5")]
rows << ["D String, JSON 5", j.("/str", '{"note":5}')]
rows << ["D String, JSON [1]", j.("/str", '{"note":[1]}')]
rows << ["D String, JSON {}", j.("/str", '{"note":{"a":1}}')]
rows << ["D String, note[a]=1", ask(d, "POST", "/str?note[a]=1")]
rows << ["D Array[String], [1, null, [2]]", j.("/strs", '{"tags":[1,null,[2]]}')]
rows << ["D Array[String], \"a\"", j.("/strs", '{"tags":"a"}')]
rows << ["D Array[Integer], [[1]]", j.("/ints", '{"ids":[[1]]}')]
rows << ["D Array[Integer], [1.5, true]", j.("/ints", '{"ids":[1.5,true]}')]
rows << ["D Hash, JSON []", j.("/hash", '{"h":[]}')]
rows << ["D Hash, JSON \"s\"", j.("/hash", '{"h":"s"}')]
puts "grape #{Grape::VERSION}"
rows.each { |label, out| puts "#{label.ljust(34)} #{out}" }
