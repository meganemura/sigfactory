# Holds the types Sigfactory::Endpoints gives the params of Grape endpoints
# to what the block reads, for writes, paths, and defaults beside the ones
# the rule's own conformance has. MISS is a value the type does not hold.
#
#   ruby -Ilib PATH/built_forms.rb [GRAPE_VERSION]
require "logger"
gem "grape", *ARGV.first(1)
require "active_support/all"
require "grape"
require "json"
require "rack/mock"
require "tmpdir"
require "sigfactory/endpoints"

ROOT = File.realpath(Dir.mktmpdir)
at_exit { FileUtils.remove_entry(ROOT) }
FORMS = []
# Each form is an app of its own, so a write in one takes no type of another.
def form(name, api, path: "/r", file: nil, method: "GET", key: "id", **request)
  FORMS << [name, api, path, file, method, key, request]
end
plain = ->(body, before = "") { "  #{before}\n  params { requires :id, type: Integer }\n  get(\"r\") do\n    #{body}\n    SEEN << params[:id]\n    {}\n  end" }

# Another way to the same object, in the block.
form "@params[:id] =", plain.(%(@params[:id] = "s" if @params)), path: "/r?id=5"
form "instance_variable_get(:@params)", plain.(%((instance_variable_get(:@params) || {})[:id] = "s")), path: "/r?id=5"
form "send(:params)[:id] =", plain.(%(send(:params)[:id] = "s")), path: "/r?id=5"
form "method(:params).call[:id] =", plain.(%(method(:params).call[:id] = "s")), path: "/r?id=5"
form "env[\"grape.request.params\"]", plain.(%((env["grape.request.params"] || {})[:id] = "s")), path: "/r?id=5"
form "control: request.params[:id] =", plain.(%(request.params[:id] = "s")), path: "/r?id=5"
# Code of the app that runs with the endpoint, and is no helper of it.
form "a method added to Grape::Endpoint", plain.("fix_id"), path: "/r?id=5", file: "class Grape::Endpoint\n  def fix_id = params[:id] = \"s\"\nend\n"
form "a module included in Grape::Endpoint", plain.("fix_id2"), path: "/r?id=5", file: "module FixId\n  def fix_id2 = params[:id] = \"s\"\nend\nGrape::Endpoint.include(FixId)\n"
form "a service with delegate :params", plain.("Service.new(self).call"), path: "/r?id=5", file: "class Service\n  delegate :params, to: :@api\n  def initialize(api) = @api = api\n  def call = params[:id] = \"s\"\nend\n"
form "a service that runs instance_eval on the endpoint", plain.("Service2.call(self)"), path: "/r?id=5", file: "class Service2\n  def self.call(api) = api.instance_eval { params[:id] = \"s\" }\nend\n"
form "a service that asks send(:params)", plain.("Service3.call(self)"), path: "/r?id=5", file: "class Service3\n  def self.call(api) = api.public_send(:params)[:id] = \"s\"\nend\n"
form "control: a service that writes x.params[:id]", plain.("Service4.call(self)"), path: "/r?id=5", file: "class Service4\n  def self.call(api) = api.params[:id] = \"s\"\nend\n"
# A required segment of the path, blank after decoding.
%w[Float BigDecimal Numeric Symbol Date DateTime Time Grape::API::Boolean Integer String].each do |type|
  %w[%20 %09 %C2%A0].each do |blank|
    form "a segment #{blank} as #{type}", "  params { requires :id, type: #{type} }\n  get(\"r/:id\") { SEEN << params[:id]; {} }", path: "/r/#{blank}"
  end
end
form "a segment %20 as Integer, no constraint", "  params { requires :id, type: Integer }\n  get(\"r/:id\", requirements: { id: /[^\\/]*/ }) { SEEN << params[:id]; {} }", path: "/r/%20"
form "route_param, %20 as Float", "  route_param :id, type: Float do\n    get(\"r\") { SEEN << params[:id]; {} }\n  end", path: "/%20/r"
# Defaults.
form "default: a TimeWithZone for Time", "  params { optional :id, type: Time, default: ActiveSupport::TimeZone[\"UTC\"].now }\n  get(\"r\") { SEEN << params[:id]; {} }"
form "default: 1, id= blank", "  params { optional :id, type: Integer, default: 1 }\n  get(\"r\") { SEEN << params[:id]; {} }", path: "/r?id="
form "default: 1, another key named id by as:", "  params { optional :id, type: Integer, default: 1\n    optional :raw, type: String, as: :id }\n  get(\"r\") { SEEN << params[:id]; {} }", path: "/r?raw=s"
form "as: id, with id sent as text", "  params { optional :id, type: Integer\n    optional :raw, type: String, as: :id }\n  get(\"r\") { SEEN << params[:id]; {} }", path: "/r?raw=s"
# Other shapes of the declaration.
form "requires, allow_blank: false, only in given", "  params { optional :id, type: Integer\n    optional :w\n    given(:w) { requires :id, type: Integer, allow_blank: false } }\n  get(\"r\") { SEEN << params[:id]; {} }"
form "allow_blank: false on Boolean, false sent", "  params { requires :id, type: Grape::API::Boolean, allow_blank: false }\n  get(\"r\") { SEEN << params[:id]; {} }", path: "/r?id=false"
form "a filter keeps the endpoint", "  before { KEPT[0] = self }\n#{plain.(%(KEPT[0].params[:id] = "s"))}", path: "/r?id=5"

SEEN = []
KEPT = []
of = lambda do |type, value|
  next true if type == "bool" && [true, false].include?(value)

  type != "bool" && value.class.ancestors.include?(Object.const_get(type))
end
ran = FORMS.each_with_index.map do |(name, body, path, file, method, key, request), index|
  root = File.join(ROOT, index.to_s)
  FileUtils.mkdir_p([File.join(root, "app"), File.join(root, "config")])
  if file
    File.write(File.join(root, "app/service.rb"), file)
    load File.join(root, "app/service.rb")
  end
  text = "class Api#{index} < Grape::API\n  format :json\n#{body}\nend\n"
  File.write(File.join(root, "app/api.rb"), text)
  load File.join(root, "app/api.rb")
  [name, Object.const_get("Api#{index}"), root, path, method, key, request]
end
puts "#{RUBY_VERSION}, grape #{Grape::VERSION}"
ran.each do |name, api, root, path, method, key, request|
  given = Sigfactory::Endpoints.inputs(root).first
  param = given&.fetch(:params)&.find { _1.fetch(:name) == key }
  type = param&.fetch(:type)
  written = type ? "#{type}#{"?" if param.fetch(:nil)}" : "none"
  SEEN.clear
  status = begin Rack::MockRequest.new(api).request(method, path, **request).status; rescue => e; e.class; end
  if SEEN.empty? then verdict, value = "refused", status
  else
    value = SEEN.first
    verdict = if type.nil? then "untyped" elsif value.nil? ? param.fetch(:nil) : of.(type, value) then "ok" else "MISS" end
    value = "#{value.inspect[0, 30]} (#{value.class.instance_method(:class) && value.singleton_class.ancestors.find { |a| !a.singleton_class? }})" rescue value = value.inspect[0, 40]
  end
  puts "#{verdict.ljust(8)} #{name.ljust(56)} #{written.ljust(14)} #{value}" unless ENV["ONLY"] && !ENV["ONLY"].split(",").include?(verdict)
end
