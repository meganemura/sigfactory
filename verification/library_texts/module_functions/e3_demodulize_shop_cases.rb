SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"A::B\".demodulize\n  def squished = \" a \".remove(\"b\")\nend\n", "config/initializers/odd.rb" => "class << ActiveSupport::Inflector\n  def demodulize(w, *) = w == \"A::B\" ? 7 : super\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e3_demodulize control", nil, "'a'", "SlugProbe#squished"], ["e3_demodulize slug", nil, "Object.new", "SlugProbe#slug"]].freeze
