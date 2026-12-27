SHOP = {
  "write" => {
    "config/initializers/alternate_time.rb" => <<~RUBY,
      Time.prepend(Module.new { def acts_like_time? = :clock })
    RUBY
    "app/models/marker_probe.rb" => <<~RUBY
      class MarkerProbe
        class AlternateDate < Date
          def acts_like_date? = :other
        end

        def day = AlternateDate.today.acts_like_date?
        def clock = Time.now.acts_like_time?
      end
    RUBY
  }
}.freeze

CASES = [
  ["marker of a subclass", nil, ":other", "MarkerProbe#day"],
  ["marker after prepend", nil, ":clock", "MarkerProbe#clock"]
].freeze
