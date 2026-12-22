# Which values reach an action under a type that its OpenAPI document does not give.
#
# The rule under attack types a read of `committee.query_hash`, `committee.request_body_hash`,
# `committee.path_hash`, and in two cases `committee.params`, from the document. Each row here
# keeps the rule's conditions as they are worded, sends one request through committee's own
# middleware, and compares the value the action reads with the type the rule gives.
# Rows of ROUTES run a small Rails app, since they ask how a request finds its action.
# FIRST=1 and STRICT=1 run that app with another place or another option of the middleware.
require "json"
require "rack"
require "rack/mock"
require "committee"

INT = { "type" => "integer" }.freeze
STR = { "type" => "string" }.freeze
JSON_TYPE = "application/json".freeze
FORM = "application/x-www-form-urlencoded".freeze

def object(properties, required: []) = { "type" => "object", "properties" => properties, "required" => required }.reject { |_, v| v == [] }
def body(schema, type: JSON_TYPE, **rest) = { "requestBody" => { "content" => { type => { "schema" => schema } } }.merge(rest.transform_keys(&:to_s)) }
def query(schema, **rest) = { "parameters" => [{ "name" => "v", "in" => "query", "schema" => schema }.merge(rest.transform_keys(&:to_s))] }
def operation(parts) = { "responses" => { "200" => { "description" => "ok" } } }.merge(parts)
def document(version: "3.0.0", **paths) = { "openapi" => version, "info" => { "title" => "t", "version" => "1" }, "paths" => paths }

def schema_of(doc)
  Committee::Drivers.load_from_data(doc, nil, parser_options: { strict_reference_validation: false })
end

HASHES = { body: "committee.request_body_hash", query: "committee.query_hash", path: "committee.path_hash", params: "committee.params" }.freeze

# What the action reads: the value, or a word for what stood in its way.
def read(env, from, key = :v)
  hash = env[HASHES.fetch(from)]
  return :no_hash if hash.nil?

  hash[key]
rescue TypeError
  :not_a_hash
end

def ask(doc, verb, path, from:, key: :v, options: {}, **request)
  seen = nil
  app = ->(env) { seen = [read(env, from, key)]; [200, {}, []] }
  stack = Committee::Middleware::RequestValidation.new(app, { schema: schema_of(doc) }.merge(options))
  status = Rack::MockRequest.new(stack).request(verb, path, request.transform_keys(&:to_s).transform_keys { |k| k == "input" ? :input : k }).status
  seen ? seen.first : :"refused_#{status}"
end

def json(value) = { input: JSON.generate(value), "CONTENT_TYPE" => JSON_TYPE }

# name, the type the rule gives, whether that type holds a value, and the request.
WAYS = [
  ["control: an integer of a JSON body", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => INT }, required: ["v"]))) }), "POST", "/a", from: :body, **json("v" => "3")) }],
  ["control: a query value of a GET", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "get" => operation(query(INT, required: true)) }), "GET", "/a?v=3", from: :query) }],
  ["the body of a DELETE", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "delete" => operation(body(object({ "v" => INT }, required: ["v"]))) }), "DELETE", "/a", from: :body, **json("v" => "x")) }],
  ["a required key of a body that is not sent", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => INT }, required: ["v"]))) }), "POST", "/a", from: :body) }],
  ["control: the same, where the document requires a body", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => INT }, required: ["v"]), required: true)) }), "POST", "/a", from: :body) }],
  ["a required key of a form, read by a symbol", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => INT }, required: ["v"]), type: FORM)) }), "POST", "/a", from: :body, input: "v=3", "CONTENT_TYPE" => FORM) }],
  ["the same, read by a string", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => INT }, required: ["v"]), type: FORM)) }), "POST", "/a", from: :body, key: "v", input: "v=3", "CONTENT_TYPE" => FORM) }],
  ["a body with two media types", "Integer", ->(v) { v.is_a?(Integer) },
    lambda do
      content = { JSON_TYPE => { "schema" => object({ "v" => INT }) }, "application/vnd.old+json" => { "schema" => object({ "v" => STR }) } }
      ask(document("/a" => { "post" => operation("requestBody" => { "content" => content }) }), "POST", "/a", from: :body, input: '{"v":"x"}', "CONTENT_TYPE" => "application/vnd.old+json")
    end],
  ["check_content_type off, and another media type", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => INT }))) }), "POST", "/a", from: :body, options: { check_content_type: false }, input: '{"v":"x"}', "CONTENT_TYPE" => "application/other+json") }],
  ["one name declared by the path item and by the operation", "Integer", ->(v) { v.is_a?(Integer) },
    lambda do
      item = { "parameters" => [{ "name" => "v", "in" => "query", "schema" => STR }], "get" => operation(query(INT)) }
      ask(document("/a" => item), "GET", "/a?v=x", from: :query)
    end],
  ["a parameter with content in place of a schema", "Integer", ->(v) { v.is_a?(Integer) },
    lambda do
      parameter = { "name" => "v", "in" => "query", "content" => { JSON_TYPE => { "schema" => INT } } }
      ask(document("/a" => { "get" => operation("parameters" => [parameter]) }), "GET", "/a?v=x", from: :query)
    end],
  ["a file: string with format binary", "String", ->(v) { v.is_a?(String) },
    lambda do
      form = Rack::Multipart::Generator.new("v" => Rack::Multipart::UploadedFile.new(io: StringIO.new("data"), filename: "a.txt")).dump
      type = "multipart/form-data"
      ask(document("/a" => { "post" => operation(body(object({ "v" => STR.merge("format" => "binary") }), type: type)) }), "POST", "/a", from: :body, key: "v",
        input: form, "CONTENT_TYPE" => "#{type}; boundary=#{Rack::Multipart::MULTIPART_BOUNDARY}")
    end],
  ["binary in a JSON body", "String", ->(v) { v.is_a?(String) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => STR.merge("format" => "binary") }))) }), "POST", "/a", from: :body, **json("v" => 3)) }],
  ["an empty date-time, where the app allows it", "DateTime", ->(v) { v.is_a?(DateTime) },
    -> { ask(document("/a" => { "get" => operation(query(STR.merge("format" => "date-time"), required: true)) }), "GET", "/a?v=", from: :query, options: { allow_empty_date_and_datetime: true }) }],
  ["OpenAPI 3.1 with the cast off, JSON 3.0 for an integer", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "post" => operation(body(object({ "v" => INT }))) }, version: "3.1.0"), "POST", "/a", from: :body, options: { coerce_form_params: false }, **json("v" => 3.0)) }],
  ["OpenAPI 3.1: a type written as a list", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "get" => operation(query({ "type" => %w[integer string] })) }, version: "3.1.0"), "GET", "/a?v=3", from: :query) }],
  ["an integer or a string by anyOf", "Integer | String", ->(v) { v.is_a?(Integer) || v.is_a?(String) },
    -> { ask(document("/a" => { "get" => operation(query({ "anyOf" => [INT, STR] })) }), "GET", "/a?v=x", from: :query) }],
  ["a body that is text", "Integer", ->(v) { v.is_a?(Integer) },
    lambda do
      content = { JSON_TYPE => { "schema" => object({ "v" => INT }) }, "text/plain" => { "schema" => STR } }
      ask(document("/a" => { "post" => operation("requestBody" => { "content" => content }) }), "POST", "/a", from: :body, key: "v", input: "a v", "CONTENT_TYPE" => "text/plain")
    end],
  ["a query key without a value", "Integer", ->(v) { v.is_a?(Integer) },
    -> { ask(document("/a" => { "get" => operation(query(INT, required: true)) }), "GET", "/a?v", from: :query) }],
  ["params of a GET: one name in the path and in the query", "Integer", ->(v) { v.is_a?(Integer) },
    lambda do
      parameters = [{ "name" => "v", "in" => "path", "required" => true, "schema" => STR }, { "name" => "v", "in" => "query", "schema" => INT }]
      ask(document("/a/{v}" => { "get" => operation("parameters" => parameters) }), "GET", "/a/x?v=3", from: :params)
    end],
  ["two middlewares, two documents", "Integer", ->(v) { v.is_a?(Integer) },
    lambda do
      seen = nil
      app = ->(env) { seen = read(env, :query); [200, {}, []] }
      inner = Committee::Middleware::RequestValidation.new(app, schema: schema_of(document("/a" => { "get" => operation(query(STR)) })))
      outer = Committee::Middleware::RequestValidation.new(inner, schema: schema_of(document("/a" => { "get" => operation(query(INT)) })))
      Rack::MockRequest.new(outer).get("/a?v=3")
      seen
    end],
  ["Rack's own params after the check of a form, for a rule that takes a form's values as text", "String", ->(v) { v.is_a?(String) },
    lambda do
      seen = nil
      app = ->(env) { seen = Rack::Request.new(env).params["v"]; [200, {}, []] }
      stack = Committee::Middleware::RequestValidation.new(app, schema: schema_of(document("/a" => { "post" => operation(body(object({ "v" => INT }), type: FORM)) })))
      Rack::MockRequest.new(stack).post("/a", input: "v=3", "CONTENT_TYPE" => FORM)
      seen
    end]
].freeze

if ENV["ROUTES"] != "0"
  require "rails"
  require "action_controller/railtie"

  class ItemsController < ActionController::Base
    skip_forgery_protection

    # The value as the action sees it, sent back by a side channel: a HEAD has no body.
    class << self; attr_accessor :seen; end

    def show = answer
    def index = answer
    def update = answer

    private

    def answer
      self.class.seen = [read(request.env, params[:from].to_sym)]
      head :ok
    end
  end

  DOC = document(
    "/items" => { "get" => operation(query(INT)) },
    "/items/{id}" => {
      "parameters" => [{ "name" => "id", "in" => "path", "required" => true, "schema" => STR }],
      "get" => operation(query(INT)), "post" => operation(body(object({ "v" => STR }))), "patch" => operation(body(object({ "v" => INT })))
    },
    "/items/search" => { "get" => operation(query(STR)) }
  )

  class RoutesApp < Rails::Application
    config.eager_load = false
    config.consider_all_requests_local = true
    config.secret_key_base = "x" * 32
    config.logger = Logger.new(nil)
    config.hosts.clear
    # FIRST=1 puts the check in front of Rails' own middleware, STRICT=1 refuses a request that no operation matches.
    ENV["FIRST"] ? config.middleware.insert_before(0, Committee::Middleware::RequestValidation, schema: schema_of(DOC)) : config.middleware.use(Committee::Middleware::RequestValidation, schema: schema_of(DOC), strict: ENV.key?("STRICT"))
    routes.append do
      get "/items" => "items#index"
      get "/all_items" => "items#index"
      get "/items/:id" => "items#show"
      patch "/items/:id" => "items#update"
      post "/items/:id" => "items#update", constraints: ->(_) { false }
    end
  end
  RoutesApp.initialize!

  def visit(verb, path, **request)
    ItemsController.seen = nil
    status = Rack::MockRequest.new(RoutesApp).request(verb, path, request.transform_keys { |k| k == :input ? k : k.to_s }).status
    ItemsController.seen ? ItemsController.seen.first : :"refused_#{status}"
  end

  integer = ->(v) { v.is_a?(Integer) }
  ROUTES = [
    ["control: GET /items", "Integer", integer, -> { visit("GET", "/items?v=3&from=query") }],
    ["HEAD /items, which Rails sends to the action of GET", "Integer", integer, -> { visit("HEAD", "/items?v=x&from=query") }],
    ["GET /items.json, by the route's own (.:format)", "Integer", integer, -> { visit("GET", "/items.json?v=x&from=query") }],
    ["GET /items/ with a slash at its end", "Integer", integer, -> { visit("GET", "/items/?v=x&from=query") }],
    ["GET //items with two slashes", "Integer", integer, -> { visit("GET", "//h/items?v=x&from=query") }],
    ["GET /all_items, a second route that no operation names", "Integer", integer, -> { visit("GET", "/all_items?v=x&from=query") }],
    ["GET /items/search: the document has it, the routes send it to show", "Integer", integer, -> { visit("GET", "/items/search?v=x&from=query") }],
    ["POST /items/1 with _method=patch", "Integer", integer, -> { visit("POST", "/items/1?from=body", **json("v" => "x"), "HTTP_X_HTTP_METHOD_OVERRIDE" => "PATCH") }]
  ].freeze
end

rows = WAYS + (defined?(ROUTES) ? ROUTES : [])
wrong = rows.count do |name, type, holds, run|
  value = begin
    run.call
  rescue StandardError => e
    :"raised #{e.class}: #{e.message[0, 80]}"
  end
  verdict = if value.is_a?(Symbol) && value.start_with?("refused") then "refused"
  elsif value.is_a?(Symbol) && value.start_with?("raised") then "ERROR"
  elsif holds.call(value) then "holds"
  else "WRONG"
  end
  shown = value.is_a?(Hash) ? "Hash with #{value.keys.first(3).inspect}" : value.inspect
  puts format("%-7s %-70s %-16s %s", verdict, name, type, shown)
  verdict == "WRONG"
end
puts "#{wrong} of #{rows.size} wrong"
