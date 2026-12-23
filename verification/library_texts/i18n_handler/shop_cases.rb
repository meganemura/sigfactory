# A locale that is not listed, and an exception handler of the app's own.
SHOP = { "write" => { "config/initializers/odd_i18n.rb" => "I18n.available_locales = [:en]\nI18n.enforce_available_locales = false\nI18n.exception_handler = ->(*) { \"a\".mb_chars }\n",
  "config/locales/zz.yml" => "zz:\n  i18n:\n    transliterate:\n      rule: odd\n",
  "app/models/han_probe.rb" => "class HanProbe\n  def slug = \"Ü\".parameterize(locale: :zz)\n  def squished = \" a \".squish\nend\n" } }.freeze
CASES = [["control", nil, "'a'", "HanProbe#squished"], ["parameterize, an unlisted locale and a handler", nil, "Object.new", "HanProbe#slug"]].freeze
