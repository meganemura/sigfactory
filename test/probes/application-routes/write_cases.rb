SHOP = {
  "write" => {
    "app/models/route_probe.rb" => <<~RUBY
      class RouteProbe
        def read
          Rails.application.instance_variable_set(:@routes, 7)
          Rails.application.routes
        end
      end
    RUBY
  }
}.freeze
CASES = [["replaced route set", nil, "7", "RouteProbe#read"]].freeze
