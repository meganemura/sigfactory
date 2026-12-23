SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/environment_probe.rb" => <<~RUBY
      class EnvironmentProbe
        def read
          slot = :@_env
          Rails.method(:instance_variable_set).call(slot, 7)
          Rails.env
        end
      end
    RUBY
  }
}.freeze
CASES = [["bound writer replaces environment", nil, "7", "EnvironmentProbe#read"]].freeze
