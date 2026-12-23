# A locale that no list names, whose rule is a text, and a handler of the
# app's own for the error that I18n raises for it: the handler's answer is
# what parameterize goes on with.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_i18n.rb" => "I18n.available_locales = [:en]\nI18n.enforce_available_locales = false\nI18n.exception_handler = ->(*) { \"a\".mb_chars }\n",
    "config/locales/zz.yml" => "zz:\n  i18n:\n    transliterate:\n      rule: odd\n",
    "app/models/text_probe.rb" => <<~RUBY
      class TextProbe
        def got = "Über".parameterize(locale: :zz)
        def got_squish = " a ".squish
      end
    RUBY
  }
}.freeze
CASES = [
  ["parameterize with a locale that no list names", nil, "Object.new", "TextProbe#got"],
  ["squish, which reads no locale", nil, "'a'", "TextProbe#got_squish"]
].freeze
