# The app writes the comparison of one length again.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/token.rb" => <<~'RUBY',
      class Token
        def self.same?(given) = ActiveSupport::SecurityUtils.secure_compare(given, "secret")
      end
    RUBY
    "config/initializers/compare.rb" => <<~'RUBY',
      ActiveSupport::SecurityUtils.define_singleton_method(:fixed_length_secure_compare) { |*| :odd }
    RUBY
  }
}.freeze

CASES = [
  ["own_fixed", nil, ":odd", "Token.same?"]
].freeze
