# frozen_string_literal: true

# Which reads of `params[:key]` in the application's controllers only run
# in a request whose route gives that key as a required path segment. The
# gem reads them too, to type a segment where the contract ships, so the
# rule lives in lib/sigfactory/route_reach.rb and the contract names it
# here.

require_relative "../../../../../lib/sigfactory/route_reach"

module Contracts
  RouteReach = Sigfactory::RouteReach
end
