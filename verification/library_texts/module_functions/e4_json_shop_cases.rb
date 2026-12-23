SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = ActiveSupport::JSON.encode(1)\n  def squished = \" a \".remove(\"b\")\nend\n", "config/initializers/odd.rb" => "class << ActiveSupport::JSON\n  def encode(*) = 7\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e4_json control", nil, "'a'", "SlugProbe#squished"], ["e4_json slug", nil, "Object.new", "SlugProbe#slug"]].freeze
