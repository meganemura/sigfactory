SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"abs\".singularize\n  def squished = \" a \".remove(\"b\")\nend\n", "config/initializers/odd.rb" => "module ActiveSupport::Inflector\n  def self.singularize(w, *) = w == \"abs\" ? 7 : super\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e2_singularize control", nil, "'a'", "SlugProbe#squished"], ["e2_singularize slug", nil, "Object.new", "SlugProbe#slug"]].freeze
