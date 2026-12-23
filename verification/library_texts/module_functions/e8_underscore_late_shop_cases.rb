SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ab\".underscore\n  def squished = \" a \".remove(\"b\")\nend\n", "app/models/turn.rb" => "class Turn\n  def self.go = ActiveSupport::Inflector.define_singleton_method(:underscore) { |*| 7 }\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e8_underscore_late control", nil, "'a'", "SlugProbe#squished"], ["e8_underscore_late slug", nil, "Object.new", "SlugProbe#slug"]].freeze
