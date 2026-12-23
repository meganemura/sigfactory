SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = ActiveSupport::JSON.encode(1)\n  def squished = \" a \".remove(\"b\")\nend\n", "config/initializers/odd.rb" => "ActiveSupport::JSON.singleton_class.prepend(Module.new { def encode(*) = 7 })\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e5_json_prepend control", nil, "'a'", "SlugProbe#squished"], ["e5_json_prepend slug", nil, "Object.new", "SlugProbe#slug"]].freeze
