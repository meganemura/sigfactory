SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n", "config/initializers/odd.rb" => "class << I18n\n  def transliterate(*, **) = \"a\".mb_chars\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["d1_sclass control", nil, "'a'", "SlugProbe#squished"], ["d1_sclass slug", nil, "Object.new", "SlugProbe#slug"]].freeze
