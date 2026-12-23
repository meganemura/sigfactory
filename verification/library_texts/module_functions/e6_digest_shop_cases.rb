SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = ActiveSupport::Digest.hexdigest(\"a\")\n  def squished = \" a \".remove(\"b\")\nend\n", "config/initializers/odd.rb" => "ActiveSupport::Digest.define_singleton_method(:hexdigest) { |*| 7 }\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["e6_digest control", nil, "'a'", "SlugProbe#squished"], ["e6_digest slug", nil, "Object.new", "SlugProbe#slug"]].freeze
