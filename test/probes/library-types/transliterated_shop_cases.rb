# A locale whose transliteration rule is a Proc that gives the characters
# of a text, which answer what parameterize calls and are no String.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/locales/odd.rb" => "{ en: { i18n: { transliterate: { rule: ->(text) { text.mb_chars } } } } }\n",
    "app/models/text_probe.rb" => <<~RUBY
      class TextProbe
        def got = "Über".parameterize
        def got_squish = " a ".squish
      end
    RUBY
  }
}.freeze
CASES = [
  ["parameterize with a rule that is a Proc", nil, "Object.new", "TextProbe#got"],
  ["squish, which reads no rule", nil, "'a'", "TextProbe#got_squish"]
].freeze
