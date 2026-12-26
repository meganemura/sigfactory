# The app writes OpenSSL's comparison again.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/token.rb" => <<~'RUBY',
      class Token
        def self.same?(given) = ActiveSupport::SecurityUtils.secure_compare(given, "secret")
      end
    RUBY
    "config/initializers/compare.rb" => <<~'RUBY',
      require "openssl"
      module OpenSSL
        def self.fixed_length_secure_compare(*) = :odd
      end
    RUBY
  }
}.freeze

CASES = [
  ["own_openssl", nil, ":odd", "Token.same?"]
].freeze
