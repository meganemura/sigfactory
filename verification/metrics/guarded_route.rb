# frozen_string_literal: true

require "action_controller"
require "action_dispatch/testing/test_request"

count = 0
[{}, { "id" => ["2"] }, { "id" => "3" }].repeated_permutation(2) do |body, query|
  [false, true].each do |cached|
    req = ActionDispatch::TestRequest.create
    req.request_parameters = body.deep_dup.with_indifferent_access
    req.set_header("action_dispatch.request.query_parameters", query.deep_dup.with_indifferent_access)
    req.set_header("action_dispatch.request.parameters", { "id" => ["stale"] })
    req.path_parameters = { id: "7" }
    raise if req.get_header("action_dispatch.request.parameters")
    req.set_header("action_dispatch.request.parameters", { "id" => ["8"] }) if cached
    controller = ActionController::Base.new
    controller.set_request!(req)
    expected = cached ? ["8"] : "7"
    raise unless controller.params[:id] == expected && controller.params["id"] == expected
    controller.params["other"] = ["4"]
    raise unless controller.params[:id] == expected
    controller.params["id"] = ["9"]
    raise unless controller.params[:id] == ["9"]
    count += 1
  end
end
puts "Action Pack #{ActionPack::VERSION::STRING}: #{count} cases"
