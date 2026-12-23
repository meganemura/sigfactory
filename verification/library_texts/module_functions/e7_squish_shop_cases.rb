SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"a\".squish\n  def squished = \" a \".remove(\"b\")\nend\n", "config/initializers/odd.rb" => "class String\n  def squish! = 7\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e7_squish control", nil, "'a'", "SlugProbe#squished"], ["e7_squish slug", nil, "Object.new", "SlugProbe#slug"]].freeze
