# frozen_string_literal: true

require "action_controller"
require "rack/mock"
require_relative "route_capture"

rules = VerifiedChanges::RouteCapture
samples = []
values = [nil, "7", ["7"]]
values.repeated_permutation(3) do |path, query, body|
  encode = ->(v) { v.nil? ? "" : Rack::Utils.build_nested_query(id: v) }
  env = Rack::MockRequest.env_for("/notes?#{encode.call(query)}", method: "POST",
    input: encode.call(body), "CONTENT_TYPE" => "application/x-www-form-urlencoded")
  request = ActionDispatch::Request.new(env)
  request.path_parameters = path.nil? ? { other_id: "8" } : { id: path }
  observed = ActionController::Parameters.new(request.params)[:id]
  raise unless observed == (path || query || body)
  samples << [request.path_parameters, "id"]
end
rules.check_paths(samples.uniq)
puts "Action Pack #{ActionPack.version}: #{samples.size} request combinations passed"
