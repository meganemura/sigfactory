# A helper that ends with capture or sanitize gives a safe buffer or nil.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/mailers/parts_mailer.rb" => <<~'RUBY',
      class PartsMailer < ActionMailer::Base
        helper PartsHelper
      end
    RUBY
    "app/helpers/parts_helper.rb" => <<~'RUBY',
      module PartsHelper
        def held(&block) = capture(&block)
        def cleaned(text) = sanitize(text)
      end
    RUBY
  }
}.freeze

CASES = [
  ["capture gives a buffer", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "PartsHelper#held"],
  ["capture of an Integer gives nil", nil, "nil", "PartsHelper#held"],
  ["sanitize gives a buffer", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "PartsHelper#cleaned"],
  ["sanitize of nil gives nil", nil, "nil", "PartsHelper#cleaned"]
].freeze
