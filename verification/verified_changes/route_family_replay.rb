# frozen_string_literal: true

require "action_controller"
require_relative "route_family"

rules = VerifiedChanges::RouteFamily
families = []
[ nil, "alias/:id", "alias", "alias(/:id)", "alias/:other_id" ].each do |alt|
  routes = ActionDispatch::Routing::RouteSet.new
  routes.draw do
    resources :notes
    get alt, to: "notes#show" if alt
  end
  families << rules.paths(routes.routes, "notes", "show", "id")
  next if alt
  families << rules.paths(routes.routes, "notes", "update", "id")
  families << rules.paths(routes.routes, "notes", "index", "id")
  families << rules.paths(routes.routes, "notes", "absent", "id")
end
raise unless families[1] == %i[scalar scalar]
raise unless rules.check_families(families) == [true, true, false, false, true, false, false, false]
puts "Action Pack #{ActionPack.version}: eight route families checked"
