# frozen_string_literal: true

# Sends a query, a form, a file, a JSON body, and a path through a
# controller, and says of which class each value of `params` was, read by
# one key, with `presence`, and by two keys.

require "stringio"
require_relative "../../../conformance"

Contracts::Conformance.run("request_values", plan: :required) do |check|
  require "action_controller"

  class RequestValuesProbeController < ActionController::Base
    skip_forgery_protection if respond_to?(:skip_forgery_protection)
    class_attribute :given, default: []

    def show
      inner = begin
        [params[:entry][:value]]
      rescue TypeError, NoMethodError
        []
      end
      self.class.given |= [params[:value], params[:value].presence, *inner].map { _1.class.name }
      head :ok
    end
  end
  routes = ActionDispatch::Routing::RouteSet.new
  routes.draw { match "/parcels(/:value)", to: RequestValuesProbeController.action(:show), via: :all }

  json = ->(text) { { "CONTENT_TYPE" => "application/json", method: "POST", input: text } }
  form = ->(text) { { "CONTENT_TYPE" => "application/x-www-form-urlencoded", method: "POST", input: text } }
  upload = lambda do |name|
    text = "--sample\r\nContent-Disposition: form-data; name=\"#{name}\"; filename=\"parcel.txt\"\r\nContent-Type: text/plain\r\n\r\nsample\r\n--sample--\r\n"
    { "CONTENT_TYPE" => "multipart/form-data; boundary=sample", method: "POST", input: text }
  end
  pairs = ["value=a", "value=", "value", "value=1", "value[]=a", "value[]", "value[key]=a", "value[][key]=a", "value[tempfile]=a", "entry[value]=a", "entry[value][]=a",
           "entry[value][key]=a", "entry=a", "entry[]=a", ""]
  # A text that a parser of times or of classes would read as another object.
  values = ["null", "true", "false", "1", "123456789012345678901234567890", "1.5", "1e400", "1E3", '"a"', '""', '"2024-01-01"', '"2024-01-01T00:00:00Z"',
            "[]", "[1, null]", '[{"key": 1}]', "{}", '{"key": 1}', '{"json_class": "Range", "a": [1, 2, false]}', '{"tempfile": "a"}', '{"^o": "Object"}']
  sent = {
    "query" => pairs.map { ["/parcels?#{_1}", {}] },
    "form" => pairs.map { ["/parcels", form.(_1)] },
    "upload" => %w[value value[] entry[value]].map { ["/parcels?value[]=a", upload.(_1)] },
    "path" => ["/parcels/a", "/parcels/1", "/parcels/true?value[]=a"].map { [_1, {}] } + [["/parcels/a", json.('{"value": 1}')]],
    "json" => values.flat_map { |value| ["{\"value\": #{value}}", "{\"entry\": {\"value\": #{value}}}", "{\"entry\": #{value}}", value] }.map { ["/parcels", json.(_1)] }
  }
  sent["upload"] = [["/parcels", upload.("value")], ["/parcels", upload.("value[]")], ["/parcels?value[]=a", upload.("entry[value]")]]

  seen = check.observing do
    sent.to_h do |way, requests|
      RequestValuesProbeController.given = []
      requests.each do |path, env|
        input = env[:input]
        status, _, body = routes.call(Rack::MockRequest.env_for(path, input ? env.merge(input: StringIO.new(input)) : env))
        body.close if body.respond_to?(:close)
        raise "Unexpected result #{status} of #{path} #{input}" unless [200, 400].include?(status)
      end
      [way, RequestValuesProbeController.given.sort]
    end
  end
  check.saw(**seen)
end
