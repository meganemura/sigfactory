# The app writes secure_compare again.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/token.rb" => <<~'RUBY',
      class Token
        def self.same?(given) = ActiveSupport::SecurityUtils.secure_compare(given, "secret")
      end
    RUBY
    "config/initializers/compare.rb" => <<~'RUBY',
      module ActiveSupport::SecurityUtils
        def self.secure_compare(*) = :odd
      end
    RUBY
  }
}.freeze

CASES = [
  ["own_compare", nil, ":odd", "Token.same?"]
].freeze
