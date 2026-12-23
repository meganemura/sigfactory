SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize(locale: :zz)\n  def squished = \" a \".squish\nend\n", "config/initializers/odd.rb" => "def I18n.transliterate(*, **) = \"a\".mb_chars\n"} }.freeze
RUN = "SlugProbe.new.slug"
CASES = [["a7_i18n_def control", nil, "'a'", "SlugProbe#squished"], ["a7_i18n_def slug", nil, "Object.new", "SlugProbe#slug"]].freeze
