# frozen_string_literal: true

# The contract of the parameters a route gives a path:
# Rails.application.routes.recognize_path("/orders/1") gives a Hash or
# raises. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; recognized_paths_conformance.rb asks a
# route set of its own.

require_relative "../../../contract"

module Contracts
  class RecognizedPaths < Contract
    about "recognize_path of a route set gives a Hash, the parameters of the route that takes the path, or raises where none does."

    SET = "ActionDispatch::Routing::RouteSet"
    PARAMETERS = "ActionDispatch::Http::Parameters"
    stands_on "actionpack",
      "lib/action_dispatch/routing/route_set.rb" => [
        "ActionDispatch::Routing::RouteSet#recognize_path: recognize_path_with_request(req, path, extras)",
        "ActionDispatch::Routing::RouteSet#recognize_path_with_request: req.path_parameters = params",
        "ActionDispatch::Routing::RouteSet#recognize_path_with_request: return req.path_parameters",
        "ActionDispatch::Routing::RouteSet#recognize_path_with_request: return path_parameters if path_parameters",
        "ActionDispatch::Routing::RouteSet#recognize_path_with_request: raise ActionController::RoutingError, \"No route matches \#{path.inspect}\""
      ],
      "lib/action_dispatch/journey/router.rb" => [
        "ActionDispatch::Journey::Router#recognize: path_parameters = req_params.merge r.defaults"
      ],
      "lib/action_dispatch/http/parameters.rb" => [
        "ActionDispatch::Http::Parameters#path_parameters=: @env[PARAMETERS_KEY] = parameters",
        "ActionDispatch::Http::Parameters#path_parameters: @env[PARAMETERS_KEY] ||= {}"
      ]
    # path_parameters= keeps what these give back, the Hash it handed them.
    # Rails 8.2 holds them in another file and class.
    stands_on "actionpack", "lib/action_dispatch/request/utils.rb" => [
      "ActionDispatch::Request::Utils.set_binary_encoding: CustomParamEncoder.encode(request, params, controller, action)",
      "ActionDispatch::Request::Utils::CustomParamEncoder.encode_for_template: return params unless encoding_template",
      "ActionDispatch::Request::Utils::CustomParamEncoder.encode: encode_for_template(params, encoding_template)"
    ]
    stands_on "actionpack", {
      "lib/action_dispatch/http/utils.rb" => [
        "ActionDispatch::Http::Utils.set_binary_encoding: CustomParamEncoder.encode(params, controller_class, action)",
        "ActionDispatch::Http::Utils::CustomParamEncoder.encode_for_template: return params unless encoding_template",
        "ActionDispatch::Http::Utils::CustomParamEncoder.encode: encode_for_template(params, encoding_template)"
      ]
    }, part: :http_utils
    # The routes of an application are of a class below, which loads the
    # routes first and then calls super.
    stands_on "railties", "lib/rails/engine/lazy_route_set.rb" => ["Rails::Engine::LazyRouteSet#recognize_path: super", "Rails::Engine::LazyRouteSet#recognize_path_with_request: super"]
    at_run_time "the parameters the environment of the request holds", free: "the request is the call's own. path_parameters= writes what the route gave there, a Hash that the router merged, " \
      "and path_parameters reads it back"
    at_run_time "the constraints of a route", free: "they say whether a route takes the path. The parameters are written before they run, and a path that no route takes raises"
    observed_by "recognized_paths_conformance"
    assumes "no constraint of a route writes the path parameters of the request it is asked about"

    # The keys are Symbols, but for a default or an extra that the app
    # writes under another key, so the type names no class of them.
    LAZY = "Rails::Engine::LazyRouteSet"
    [SET, LAZY].each do |owner|
      gives "#{owner}#recognize_path", "(untyped path, ?untyped environment) -> ::Hash[untyped, untyped]",
        by: ["#{LAZY}#recognize_path", "#{LAZY}#recognize_path_with_request", "#{SET}#recognize_path", "#{SET}#recognize_path_with_request", "ActionDispatch::Journey::Router#recognize", "#{PARAMETERS}#path_parameters=", "#{PARAMETERS}#path_parameters",
          *%w[Request Http].flat_map { |place| ["ActionDispatch::#{place}::Utils.set_binary_encoding", "ActionDispatch::#{place}::Utils::CustomParamEncoder.encode", "ActionDispatch::#{place}::Utils::CustomParamEncoder.encode_for_template"] }],
        calls: ["#{SET}#recognize_path_with_request"]
    end

    SEEN = { "a_path" => "hash", "a_path_with_a_key" => "hash", "a_path_of_an_engine" => "hash", "a_path_no_route_takes" => "raised" }.freeze

    def self.write(page)
      page.observed(paths: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("paths")
      lean.decide "agrees", lean.list(SEEN.keys.map { |path| lean.tuple(lean.string(path), lean.tag(seen.fetch(path))) }),
        about: "Each path that a route takes gave a Hash, and one that none takes raised."
    end

    def self.examples(_probe, _report) = nil
  end
end
