SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize(locale: :zz)\n  def squished = \" a \".squish\nend\n", "config/locales/zz.yml" => "zz:\n  i18n:\n    transliterate:\n      rule: odd\n", "config/initializers/a_locales.rb" => "I18n.available_locales = [:en]\n"} }.freeze
RUN = "(SlugProbe.new.slug rescue $!)"
CASES = [["a0 control", nil, "'a'", "SlugProbe#squished"], ["a0 slug", nil, "Object.new", "SlugProbe#slug"]].freeze
