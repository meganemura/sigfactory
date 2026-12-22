SHOP = {
  "write" => {
    "app/models/cache_reader.rb" => <<~RUBY
      class CacheReader
        def read
          Rails.cache = 7
          Rails.cache
        end
      end
    RUBY
  }
}.freeze
CASES = [["replacement cache", nil, "7", "CacheReader#read"]].freeze
