SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize(locale: :zz)\n  def squished = \" a \".squish\nend\n", "app/models/turn.rb" => "class Turn\n  def self.go\n    I18n.backend = Class.new(I18n::Backend::Simple) { def transliterate(*) = \"a\".mb_chars }.new\n    I18n.enforce_available_locales = false\n  end\nend\n"} }.freeze
RUN = "(Turn.go; SlugProbe.new.slug)"
CASES = [["a8_backend control", nil, "'a'", "SlugProbe#squished"], ["a8_backend slug", nil, "Object.new", "SlugProbe#slug"]].freeze
