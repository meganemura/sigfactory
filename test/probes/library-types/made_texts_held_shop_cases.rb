# What the bodies of Active Support read at run time, with a value of the
# app's: a class below String or Array, a transliteration rule that is a
# Proc, another digest class, and another encoder. Object.new stands for a
# value of no class that the type may name.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_values.rb" => <<~RUBY,
      class Loud < String
        def dup = :loud
      end

      class Pile < Array
        def reject = 5
      end

      class ShortDigest
        def self.hexdigest(_) = [1]
      end
      ActiveSupport::Digest.hash_digest_class = ShortDigest

      class OddEncoder
        def initialize(options = nil) = nil
        def encode(value) = value
      end
      ActiveSupport.json_encoder = OddEncoder
    RUBY
    "app/models/text_probe.rb" => <<~RUBY
      class TextProbe
        def got_cut = Loud.new("a").truncate(5)
        def got_kept = Pile.new([1]).compact_blank
        def got_digest = ActiveSupport::Digest.hexdigest("a")
        def got_json = ActiveSupport::JSON.encode(nil)
      end
    RUBY
  }
}.freeze
CASES = [
  ["truncate of a class below String with its own dup", nil, ":loud", "TextProbe#got_cut"],
  ["compact_blank of a class below Array with its own reject", nil, "5", "TextProbe#got_kept"],
  ["hexdigest with a digest class of the app's", nil, "[1]", "TextProbe#got_digest"],
  ["encode with an encoder of the app's", nil, "nil", "TextProbe#got_json"]
].freeze
