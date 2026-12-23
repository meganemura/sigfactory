SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n", "app/models/turn.rb" => "class Turn\n  def self.go\n    def I18n.transliterate(*, **) = \"a\".mb_chars\n  end\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["d8_model control", nil, "'a'", "SlugProbe#squished"], ["d8_model slug", nil, "Object.new", "SlugProbe#slug"]].freeze
