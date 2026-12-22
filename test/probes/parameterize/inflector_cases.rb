SHOP = {
  "write" => {
    "app/models/slug_probe.rb" => <<~RUBY
      class SlugProbe
        def slug
          ActiveSupport::Inflector.define_singleton_method(:parameterize) { |*args| 7 }
          "title".parameterize
        end
      end
    RUBY
  }
}.freeze
CASES = [["replacement inflector", nil, "7", "SlugProbe#slug"]].freeze
