# secure_compare gives true or false.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/token.rb" => <<~'RUBY',
      class Token
        def self.same?(given) = ActiveSupport::SecurityUtils.secure_compare(given, "secret")
      end
    RUBY
  }
}.freeze

CASES = [
  ["two texts give true or false", nil, "true", "Token.same?"]
].freeze
