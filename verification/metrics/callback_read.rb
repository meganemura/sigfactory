# frozen_string_literal: true

require "action_controller"
require "action_dispatch/testing/test_request"
require_relative "../../lib/sigfactory/route_reach"

cases = {
  unrelated: 'def prepare; params[:other] = []; end',
  direct: 'def prepare; params[:id] = []; end',
  alias_write: 'def prepare; copy = params; copy["id"] = []; end',
  keyword: 'def prepare(x: (params[:id] = [])); end',
  default: 'def prepare(x = (params[:id] = [])); end'
}
mismatches = []
cases.each do |label, definition|
  owner = "Sample#{label.capitalize}Controller"
  observed = {
    "classes" => { owner => { "ancestors" => [owner], "modules" => [] } },
    "routes" => [{ "class" => owner, "action" => "show", "required" => ["id"] }],
    "hooks" => {}, "dynamic" => false, "blocks" => 0
  }
  source = <<~CODE
    class #{owner} < ActionController::Base
      before_action :prepare
      def show
        self.response_body = params[:id].class.name
      end
      private
      #{definition}
    end
  CODE
  reach = Sigfactory::RouteReach
  summary = reach.summary("app/controllers/sample_controller.rb" => source)
  rows = reach.held(summary, observed, reach.controller_calls({})).fetch(owner)
  raise unless rows.one?
  Object.module_eval(source)
  request = ActionDispatch::TestRequest.create
  request.path_parameters = { id: "7" }
  response = ActionDispatch::Response.new
  Object.const_get(owner).new.dispatch(:show, request, response)
  mismatches << label if rows.first.fetch("reason").nil? && response.body != "String"
  puts [label, rows.first.fetch("reason") || "accepted", response.body].join(" | ")
end
abort "unsound acceptance: #{mismatches.join(", ")}" unless mismatches.empty?
