SHOP = {
  "write" => {
    "app/models/route_probe.rb" => <<~RUBY
      class RouteProbe
        def read
          app = Shop::Application.new
          app.instance_variable_set(:@routes, 7)
          app.routes
        end
      end
    RUBY
  }
}.freeze
CASES = [["another instance", nil, "7", "RouteProbe#read"]].freeze
