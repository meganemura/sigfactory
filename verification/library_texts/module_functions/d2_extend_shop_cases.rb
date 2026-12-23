SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n", "config/initializers/odd.rb" => "I18n.extend(Module.new { def transliterate(*, **) = \"a\".mb_chars })\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["d2_extend control", nil, "'a'", "SlugProbe#squished"], ["d2_extend slug", nil, "Object.new", "SlugProbe#slug"]].freeze
