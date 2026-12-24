# The app writes the text of the output buffer.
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
    "app/models/raw.rb" => <<~'RUBY',
      class Raw
        def self.write(buffer) = buffer.instance_variable_set(:@raw_buffer, Odd.new)
      end
    RUBY
    "app/models/odd.rb" => <<~'RUBY',
      class Odd
        def html_safe = :odd
      end
    RUBY
  }
}.freeze

CASES = [
  ["raw_buffer_written", nil, ":odd", "PartsHelper#held"],
].freeze
