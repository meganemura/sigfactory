SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "config/initializers/env_patch.rb" => "ActiveSupport::StringInquirer.include(Module.new { def empty? = 7 })\n",
    "app/models/environment_probe.rb" => <<~RUBY
      class EnvironmentProbe
        def read = Rails.env.empty?
      end
    RUBY
  }
}.freeze
CASES = [["anonymous mixin intercepts inherited predicate", nil, "7", "EnvironmentProbe#read"]].freeze
