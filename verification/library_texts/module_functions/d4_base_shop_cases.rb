SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n", "config/initializers/odd.rb" => "module I18n::Base\n  def transliterate(*, **) = \"a\".mb_chars\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["d4_base control", nil, "'a'", "SlugProbe#squished"], ["d4_base slug", nil, "Object.new", "SlugProbe#slug"]].freeze
