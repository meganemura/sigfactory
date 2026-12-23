SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n", "config/initializers/odd.rb" => "def (ActiveSupport::Inflector).transliterate(*, **) = \"a\".mb_chars\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["d7_inflector_in control", nil, "'a'", "SlugProbe#squished"], ["d7_inflector_in slug", nil, "Object.new", "SlugProbe#slug"]].freeze
