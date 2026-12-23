SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ab\".underscore\n  def squished = \" a \".remove(\"b\")\nend\n", "config/initializers/odd.rb" => "def (ActiveSupport::Inflector).underscore(w, *) = w == \"Ab\" ? 7 : super\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e1_underscore control", nil, "'a'", "SlugProbe#squished"], ["e1_underscore slug", nil, "Object.new", "SlugProbe#slug"]].freeze
