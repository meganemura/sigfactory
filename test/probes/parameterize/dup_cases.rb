SHOP = {
  "write" => {
    "app/models/slug_probe.rb" => <<~RUBY
      class SlugProbe
        def gsub!(*args) = nil
        def slug
          text = +"title"
          replacement = self
          text.define_singleton_method(:dup) { replacement }
          text.parameterize(separator: "", preserve_case: true)
        end
      end
    RUBY
  }
}.freeze
CASES = [["replacement duplicate", nil, "Instance[%w[SlugProbe Object Kernel BasicObject]]", "SlugProbe#slug"]].freeze
