SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "config/initializers/env_patch.rb" => "Rails.env.define_singleton_method(:empty?) { 7 }\n",
    "app/models/environment_probe.rb" => <<~RUBY
      class EnvironmentProbe
        def read = Rails.env.empty?
      end
    RUBY
  }
}.freeze
CASES = [["replaced inherited predicate", nil, "7", "EnvironmentProbe#read"]].freeze
