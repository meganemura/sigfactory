# A handler of I18n's errors that the app sets while it runs, which the
# booted app does not show.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/text_probe.rb" => <<~RUBY
      class TextProbe
        def self.arm = I18n.exception_handler = ->(*) { "a".mb_chars }
        def got = "Über".parameterize(locale: :zz)
        def got_squish = " a ".squish
      end
    RUBY
  }
}.freeze
CASES = [
  ["parameterize with a handler set while the app runs", nil, "Object.new", "TextProbe#got"],
  ["squish, which reads no locale", nil, "'a'", "TextProbe#got_squish"]
].freeze
