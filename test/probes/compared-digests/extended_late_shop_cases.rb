# A call after the boot extends the module with a secure_compare of its own.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/token.rb" => <<~'RUBY',
      class Token
        def self.same?(given) = ActiveSupport::SecurityUtils.secure_compare(given, "secret")
      end
    RUBY
    "app/models/lax.rb" => <<~'RUBY',
      module Lax
        def secure_compare(*) = :odd
        def self.start = ActiveSupport::SecurityUtils.singleton_class.prepend(self)
      end
    RUBY
  }
}.freeze

CASES = [
  ["extended_late", nil, ":odd", "Token.same?"]
].freeze
