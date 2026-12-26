# The app writes the escape that capture ends with again.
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
    "config/initializers/escapes.rb" => <<~'RUBY',
      module ActiveSupport::CoreExt::ERBUtil
        def html_escape(_) = :odd
      end
    RUBY
  }
}.freeze

CASES = [
  ["own_escape", nil, ":odd", "PartsHelper#held"],
].freeze
