# frozen_string_literal: true

# The contract of what a controller reads from the parameters of a
# request: `params[:token]` is a value that a query, a form, a JSON body,
# or the path can hold, so its class is one of a few. README.md beside
# this file says what it stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature: the gem types the parameter of a method of the app that is
# handed such a value (lib/sigfactory/request_values.rb), and leaves the
# read itself as it was. It loads no gem; request_values_conformance.rb
# sends the requests.

require_relative "../../../contract"

module Contracts
  class RequestValues < Contract
    about "A value read from the parameters of a request: a String, an Integer, a Float, true, false, nil, an Array, an uploaded file, or Parameters."

    stands_on "actionpack",
      "lib/action_dispatch/http/parameters.rb" => [
        "ActionDispatch::Http::Parameters#parameters: request_parameters.merge(query_parameters)",
        "ActionDispatch::Http::Parameters#parameters: params.merge!(path_parameters)",
        "ActionDispatch::Http::Parameters#parse_formatted_parameters: strategy = parsers.fetch(content_mime_type.symbol) { return yield }",
        "ActionDispatch::Http::Parameters#parse_formatted_parameters: strategy.call(raw_post)",
        "ActionDispatch::Http::Parameters#params_parsers: ActionDispatch::Request.parameter_parsers"
      ],
      "lib/action_dispatch/http/request.rb" => [
        "ActionDispatch::Request#GET: rack_query_params = ActionDispatch::ParamBuilder.from_query_string(rack_request.query_string, encoding_template: encoding_template)",
        "ActionDispatch::Request#GET: set_header k, rack_query_params",
        "ActionDispatch::Request#POST: pr = parse_formatted_parameters(params_parsers) do",
        "ActionDispatch::Request#POST: ActionDispatch::ParamBuilder.from_pairs(param_list, encoding_template: encoding_template)",
        "ActionDispatch::Request#POST: pr = ActionDispatch::ParamBuilder.from_hash(pr, encoding_template: encoding_template)",
        "ActionDispatch::Request#POST: self.request_parameters = pr",
        "ActionDispatch::Request#request_parameters_list: ActionDispatch::QueryParser.each_pair(form_vars)",
        "ActionDispatch::Request#fallback_request_parameters: rack_request.POST"
      ],
      "lib/action_dispatch/http/param_builder.rb" => [
        "ActionDispatch::ParamBuilder#from_query_string: from_pairs QueryParser.each_pair(qs, separator), encoding_template: encoding_template",
        "ActionDispatch::ParamBuilder#from_pairs: v = ActionDispatch::Http::UploadedFile.new(v)",
        "ActionDispatch::ParamBuilder#from_pairs: store_nested_param(params, k, v, 0, encoding_template)",
        "ActionDispatch::ParamBuilder#store_nested_param: params[k] = v",
        "ActionDispatch::ParamBuilder#store_nested_param: params[k] ||= []",
        "ActionDispatch::ParamBuilder#store_nested_param: params[k] ||= make_params",
        [["ActionDispatch::ParamBuilder#from_hash: hash = Request::Utils.normalize_encode_params(hash)"],
         ["ActionDispatch::ParamBuilder#from_hash: hash = Http::Utils.normalize_encode_params(hash)"]]
      ],
      "lib/action_controller/metal/strong_parameters.rb" => [
        "ActionController::StrongParameters#params: Parameters.new(request.parameters, context)",
        "ActionController::Parameters#[]: convert_hashes_to_parameters(key, @parameters[key])",
        "ActionController::Parameters#convert_hashes_to_parameters: converted = convert_value_to_parameters(value)",
        "ActionController::Parameters#convert_value_to_parameters: converted = value.map { |_| convert_value_to_parameters(_) }",
        "ActionController::Parameters#convert_value_to_parameters: self.class.new(value, @logging_context)"
      ]
    stands_on "activesupport",
      "lib/active_support/json/decoding.rb" => [
        [["ActiveSupport::JSON::<<self#decode: ::JSON.parse(json)"],
         ["ActiveSupport::JSON::<<self#decode: data = ::JSON.parse(json, **options)"]],
        "ActiveSupport::JSON::<<self#decode: if ActiveSupport.parse_json_times"
      ],
      "lib/active_support/hash_with_indifferent_access.rb" => ["ActiveSupport::HashWithIndifferentAccess#[]: super(convert_key(key))"],
      "lib/active_support/core_ext/object/blank.rb" => ["Object#presence: self if present?"]
    # What becomes of a JSON body before it is joined. A newer Action Pack
    # holds the same two methods in another file.
    stands_on "actionpack", { "lib/action_dispatch/request/utils.rb" => [
      "ActionDispatch::Request::Utils.normalize_encode_params: NoNilParamEncoder.normalize_encode_params params",
      "ActionDispatch::Request::Utils::ParamEncoder.normalize_encode_params: hwia[key] = normalize_encode_params(val)"
    ] }, part: :request_utils
    stands_on "actionpack", { "lib/action_dispatch/http/utils.rb" => [
      "ActionDispatch::Http::Utils.normalize_encode_params: NoNilParamEncoder.normalize_encode_params params",
      "ActionDispatch::Http::Utils::ParamEncoder.normalize_encode_params: hwia[key] = normalize_encode_params(val)"
    ] }, part: :http_utils
    at_run_time "ActionDispatch::Request.parameter_parsers", guarded: "Sigfactory::Reflect.other_holders says whether the booted app reads a body with another parser than Rails' own for JSON"
    at_run_time "ActiveSupport.parse_json_times", guarded: "Sigfactory::Reflect.other_holders says whether the booted app turns the times of a JSON body into objects"
    at_run_time "ActionDispatch::ParamBuilder.default", guarded: "Sigfactory::Reflect.other_holders says whether the booted app builds the parameters with an object of another class"
    at_run_time "JSON.parse", guarded: "Sigfactory::Reflect.other_holders says whether another library answers it than the json gem"
    # It sends a query, forms, JSON bodies, and a path through a controller.
    observed_by "request_values_conformance"
    assumes "no gem writes a value of another class into the parameters of a request, and none puts a module in front of a method that reads them; " \
            "the app's own texts are read for a place that may on each run"

    READ = "ActionDispatch::Http::Parameters#parameters"
    BY = [premises, *parts.values].flat_map { |files| files.values.flat_map(&:values) }.flatten.map { _1.split(": ", 2).first }.uniq.freeze
    forwards READ, by: BY

    # What the conformance must see: the classes that `params[:value]`,
    # that with `.presence`, and `params[:entry][:value]` gave, by the way
    # the value came.
    TEXTS = %w[ActionController::Parameters Array NilClass String].freeze
    SEEN = {
      "query" => TEXTS, "form" => TEXTS, "upload" => ["ActionDispatch::Http::UploadedFile", "Array"], "path" => %w[String],
      "json" => (TEXTS + %w[FalseClass Float Integer TrueClass]).sort
    }.freeze
    CLASSES = { "NilClass" => :nothing, "TrueClass" => :truth, "FalseClass" => :truth, "Integer" => :integer, "Float" => :float, "String" => :text,
                "Array" => :list, "ActionController::Parameters" => :parameters, "ActionDispatch::Http::UploadedFile" => :upload }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
    end

    # RequestValues.lean holds each class that a read gave to those the
    # model gives.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = SEEN.keys.map { |way| lean.tuple(lean.tag(way.to_sym), lean.tags(seen.fetch(way).map { CLASSES.fetch(_1, :other) }.uniq)) }
      lean.decide "agrees", lean.list(rows), about: "Each read gave a value that its way into the request can bring."
    end
  end
end
