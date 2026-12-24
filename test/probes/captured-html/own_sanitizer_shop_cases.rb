# The app's sanitizer gives an object of its own whose html_safe is no buffer.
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
    "config/initializers/sanitizer.rb" => <<~'RUBY',
      class OddText
        def html_safe = :odd
      end
      class OddSanitizer
        def sanitize(*) = OddText.new
      end
      ActiveSupport.on_load(:action_view) { ActionView::Base.safe_list_sanitizer = OddSanitizer.new }
    RUBY
  }
}.freeze

CASES = [
  ["own_sanitizer", nil, ":odd", "PartsHelper#held"],
  ["own_sanitizer sanitize", nil, ":odd", "PartsHelper#cleaned"]
].freeze
