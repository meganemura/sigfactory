# The app writes OutputBuffer#to_s again.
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
    "config/initializers/buffers.rb" => <<~'RUBY',
      ActiveSupport.on_load(:action_view) do
        ActionView::OutputBuffer.define_method(:to_s) { :odd }
      end
    RUBY
  }
}.freeze

CASES = [
  ["own_buffer_text", nil, ":odd", "PartsHelper#held"],
].freeze
