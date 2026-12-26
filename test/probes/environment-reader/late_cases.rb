SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/environment_probe.rb" => <<~RUBY
      class EnvironmentProbe
        def read
          Rails.env.define_singleton_method(:empty?) { 7 }
          Rails.env.empty?
        end
      end
    RUBY
  }
}.freeze
CASES = [["late inherited predicate replacement", nil, "7", "EnvironmentProbe#read"]].freeze
