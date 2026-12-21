# frozen_string_literal: true

require "action_dispatch"

module ReceiverKey
  module Changed
    refine Array do
      def join(*) = 7
    end
  end

  module Caller
    using Changed
    def self.read(array) = array.join(",")
  end

  def self.check
    array = [1, 2]
    raise unless array.join(",") == "1,2" && Caller.read(array) == 7

    routes = ActionDispatch::Routing::RouteSet.new
    routes.draw { get "/a", to: "a#index", as: :a }
    copies = [routes.dup, routes.clone]
    copies.each do |copy|
      raise if copy.equal?(routes)
      raise unless copy.named_routes.equal?(routes.named_routes)
      raise unless copy.url_helpers.respond_to?(:a_path)
    end
    raise if routes.class.new.url_helpers.respond_to?(:a_path)

    def routes.url_helpers = Module.new

    raise if routes.clone.url_helpers.respond_to?(:a_path)
    raise unless routes.dup.url_helpers.respond_to?(:a_path)
    puts "Action Pack #{Gem.loaded_specs.fetch('actionpack').version}, receiver checks passed"
  end
end

ReceiverKey.check if $PROGRAM_NAME == __FILE__
