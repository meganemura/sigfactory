# The app writes String#html_safe again, whose value both methods give.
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
    "config/initializers/texts.rb" => <<~'RUBY',
      class String
        def html_safe = :odd
      end
    RUBY
  }
}.freeze

CASES = [
  ["own_html_safe", nil, ":odd", "PartsHelper#held"],
  ["own_html_safe sanitize", nil, ":odd", "PartsHelper#cleaned"]
].freeze
