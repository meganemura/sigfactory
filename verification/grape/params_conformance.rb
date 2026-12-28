# frozen_string_literal: true

# Holds the types that Sigfactory::Endpoints gives the params of Grape
# endpoints to what real requests put there. It defines an API of its own,
# sends it requests with a fixed seed, and compares each param the block
# reads with its type. A second set of endpoints writes its params in the
# ways a rule must see, and each must have no type.
#
#   ruby -Ilib verification/grape/params_conformance.rb [GRAPE_VERSION]
#
# CI runs it on the grape of the Gemfile. Another version runs outside the
# bundle, once it is installed.
require "logger"
gem "grape", *ARGV.first(1)
require "active_support/all"
require "grape"
require "bigdecimal"
require "json"
require "rack/mock"
require "sigfactory/booted/endpoints"

SEEN = [] #: Array[untyped]
TYPES = { i: Integer, f: Float, bd: BigDecimal, n: Numeric, s: String, sy: Symbol, d: Date, dt: DateTime, t: Time, b: Grape::API::Boolean }.freeze

class CheckedApi < Grape::API
  format :json
  content_type :form, "application/x-www-form-urlencoded"
  rescue_from(:all) { |error| error!({ error: error.class.name }, 500) }

  helpers { params(:shared) { optional :sh, type: Integer } }

  params do
    requires :id, type: Integer
    use :shared
    TYPES.each do |name, type|
      optional name, type: type
      optional :"#{name}_blank", type: type, allow_blank: false
    end
    optional :di, type: Integer, default: 1
    optional :db, type: Grape::API::Boolean, default: false
    optional :dn, type: Integer, default: nil
    optional :val, type: Integer, values: [1, 2]
    optional :twice, type: Integer
    optional :twice, type: String
    with(documentation: {}) { optional :wi, type: Integer }
    given(:i) { optional :gi, type: Integer }
    optional :h, type: Hash do
      optional :i, type: String
    end
    optional :arr, type: [Integer]
  end
  post "a/:id" do
    SEEN << params.dup
    {}
  end

  params do
    requires :ri, type: Integer, allow_blank: false
    requires :rs, type: String, allow_blank: false
    requires :rb, type: Grape::API::Boolean, allow_blank: false
    optional :sid, type: String
    optional :o, type: Integer
  end
  post "b/:sid(/:o)" do
    SEEN << params.dup
    {}
  end
end

# Mounted, so each block belongs to two endpoints.
class MountingApi < Grape::API
  mount CheckedApi
end

# Each block here reads a String or nothing where the declaration says
# Integer, through a write that stands in the text.
class WritingApi < Grape::API
  format :json
  rescue_from(:all) { |error| error!({ error: error.class.name }, 500) }

  helpers do
    def overwrite = params[:id] = "written"
  end
  params { requires :id, type: Integer }
  post("helper") { overwrite; SEEN << params.dup; {} }

  namespace :kept do
    before { @kept = params }
    params { requires :id, type: Integer }
    post do
      @kept[:id] = "written"
      SEEN << params.dup
      {}
    end
  end
end

class LateApi < Grape::API
  format :json
  after_validation { params[:id] = "written" }
  params { requires :id, type: Integer }
  post("late") { SEEN << params.dup; {} }

  params { requires :id, type: Integer }
  post "same" do
    params.itself[:id] = "written"
    SEEN << params.dup
    {}
  end
end

class DefaultApi < Grape::API
  format :json
  params { optional :id, type: Integer, default: -> { "written" } }
  post("default") { SEEN << params.dup; {} }
end

class DeclaredApi < Grape::API
  format :json
  params do
    requires :id, type: Integer, allow_blank: false
    optional :note, type: String
  end
  post "copy" do
    SEEN << [declared(params)[:id], declared(params)["note"]]
    {}
  end

  params do
    requires :id, type: Integer
    optional :name, type: String, as: :id
  end
  post("rename") { SEEN << declared(params)[:id]; {} }

  params do
    requires :id, type: Integer
    optional :group, type: Hash do
      optional :id, type: String
    end
  end
  post("nested") { SEEN << declared(params)[:group][:id]; {} }

  params { requires :id, type: Integer }
  post("write") { params[:id] = "late"; SEEN << declared(params)[:id]; {} }

  params { optional :note, type: String }
  post("omit") { SEEN << declared(params, include_missing: false).key?(:note); {} }
end

VALUES = [nil, "", " ", "1", "2", "x", "true", "false", "2020-01-01", "2020-01-01T00:00:00Z", 0, 1, 2, 1.5, true, false, [], ["1"], {},
          { "i" => "1" }, "1.5", "\u0000", "\u00e9", 2**70, [nil], "a/b"].freeze

# @rbs type: String
# @rbs value: untyped
def of?(type, value) = type == "bool" ? [true, false].include?(value) : value.is_a?(Object.const_get(type))

inputs = Sigfactory::Endpoints.inputs(__dir__).to_h { |input| [input.fetch(:line), input] }
line = ->(api, path) { api.endpoints.flat_map { |each| each.options[:app] ? each.options[:app].endpoints : [each] }.find { |each| each.routes.any? { _1.path.include?(path) } }.source.source_location.last }

if defined?(Grape::DeclaredParamsHandler) && Grape::DeclaredParamsHandler.private_method_defined?(:declare_leaf)
  request = Rack::MockRequest.new(DeclaredApi)
  { "/copy" => [5, nil], "/rename" => "five", "/nested" => "inner", "/write" => "late", "/omit" => false }.each do |path, expected|
    input = inputs.fetch(line.call(DeclaredApi, path))
    typed = input.fetch(:declared) && input.fetch(:params).any? { _1.fetch(:type) }
    raise "unexpected declared type at #{path}: #{input}" unless typed == (path == "/copy")

    SEEN.clear
    request.post(path, "CONTENT_TYPE" => "application/json", :input => JSON.generate(id: "5", name: "five", group: { id: "inner" }))
    raise "declared at #{path}: #{SEEN.inspect}" unless SEEN == [expected]
  end
end

random = Random.new(7)
client = Rack::MockRequest.new(MountingApi)
rows = [["/a/:id", "a"], ["/b/:sid", "b"]].map { |path, name| [name, inputs.fetch(line.call(CheckedApi, path)).fetch(:params)] }
bad = Hash.new(0)
checked = 0
4000.times do
  name, params = rows.sample(random: random)
  body = params.sample(random.rand(0..5), random: random).to_h { [_1.fetch(:name), VALUES.sample(random: random)] }
  given = { "ri" => ["1", 1, 5].sample(random: random), "rs" => ["a", " b"].sample(random: random), "rb" => [true, false, "true"].sample(random: random) }
  body.merge!(given) { |_, one, other| random.rand < 0.2 ? one : other } if name == "b"
  path = "/#{name}/#{%w[1 5 abc %20 0 -1 1.5 %31].sample(random: random)}#{["", "/3", "/"].sample(random: random) if name == "b"}"
  SEEN.clear
  if random.rand < 0.5
    client.post(path, "CONTENT_TYPE" => "application/json", :input => JSON.generate(body))
  else
    client.post("#{path}?#{body.to_query}", "CONTENT_TYPE" => "application/x-www-form-urlencoded", :input => body.first(1).to_h.to_query)
  end
  seen = SEEN.first or next
  params.each do |param|
    type = param.fetch(:type) or next
    value = seen[param.fetch(:name)]
    checked += 1
    bad["#{param.fetch(:name)}: #{type}#{"?" if param.fetch(:nil)} got #{value.class}"] += 1 unless value.nil? ? param.fetch(:nil) : of?(type, value)
  end
end

writes = [[WritingApi, "/helper"], [WritingApi, "/kept"], [LateApi, "/late"], [LateApi, "/same"], [DefaultApi, "/default"]].map do |api, path|
  SEEN.clear
  Rack::MockRequest.new(api).post(path, "CONTENT_TYPE" => "application/json", :input => JSON.generate(path == "/default" ? {} : { id: 5 }))
  typed = inputs.fetch(line.call(api, path)).fetch(:params).any? { _1.fetch(:type) }
  bad["#{path}: read #{SEEN.first&.fetch(:id).inspect}"] += 1 if typed || SEEN.first&.fetch(:id) != "written"
  path
end

puts "grape #{Gem.loaded_specs.fetch("grape").version}: #{checked} values held to #{rows.sum { |_, params| params.count { _1.fetch(:type) } }} types, #{writes.size} written params with no type, #{bad.size} wrong"
bad.each { |what, count| puts "  #{count} #{what}" }
exit 1 if bad.any? || checked.zero?
