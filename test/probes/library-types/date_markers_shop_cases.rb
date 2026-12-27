SHOP = {
  "write" => {
    "app/models/marker_probe.rb" => <<~RUBY
      class MarkerProbe
        def day = Date.today.acts_like_date?
        def calendar = DateTime.now.acts_like_date?
        def timestamp = DateTime.now.acts_like_time?
        def clock = Time.now.acts_like_time? { raise }
        def zoned = Time.current.acts_like_time?
      end
    RUBY
  }
}.freeze

CASES = %w[day calendar timestamp clock zoned].map { |name| ["marker for #{name}", nil, "true", "MarkerProbe##{name}"] }.freeze
