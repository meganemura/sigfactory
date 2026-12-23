SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n", "app/models/turn.rb" => "class Turn\n  def self.go = I18n.define_singleton_method(:transliterate) { |*, **| \"a\".mb_chars }\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["d5_text control", nil, "'a'", "SlugProbe#squished"], ["d5_text slug", nil, "Object.new", "SlugProbe#slug"]].freeze
