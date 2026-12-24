# The app's own helper answers capture ahead of Action View's.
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
        def capture(*) = :odd
        def sanitize(*) = :odd
      end
    RUBY
  }
}.freeze

CASES = [
  ["own_capture", nil, ":odd", "PartsHelper#held"],
  ["own_capture sanitize", nil, ":odd", "PartsHelper#cleaned"]
].freeze
