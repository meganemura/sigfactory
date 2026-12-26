SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/environment_probe.rb" => <<~RUBY
      class EnvironmentProbe
        def read
          Rails.instance_variable_set(:@_env, 7)
          Rails.env
        end
      end
    RUBY
  }
}.freeze
CASES = [["replaced environment", nil, "7", "EnvironmentProbe#read"]].freeze
