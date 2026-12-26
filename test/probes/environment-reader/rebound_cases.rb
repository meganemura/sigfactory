SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "config/initializers/env_patch.rb" => "module Shadow; def empty? = 7; end; ActiveSupport::StringInquirer.include(Shadow); Object.send(:remove_const, :Shadow); module Shadow; end\n",
    "app/models/environment_probe.rb" => <<~RUBY
      class EnvironmentProbe
        def read = Rails.env.empty?
      end
    RUBY
  }
}.freeze
CASES = [["rebound mixin intercepts inherited predicate", nil, "7", "EnvironmentProbe#read"]].freeze
