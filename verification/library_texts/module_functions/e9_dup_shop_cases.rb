SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"abs\".singularize\n  def squished = \" a \".remove(\"b\")\nend\n", "app/models/turn.rb" => "class Turn\n  def self.go = ActiveSupport::Inflector.extend(Loud)\nend\nmodule Loud\n  def singularize(*) = 7\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e9_dup control", nil, "'a'", "SlugProbe#squished"], ["e9_dup slug", nil, "Object.new", "SlugProbe#slug"]].freeze
