SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n", "config/initializers/odd.rb" => "module ActiveSupport::Inflector\n  def self.parameterize(*, **) = \"a\".mb_chars\nend\n"} }.freeze
RUN = "((Turn.go if defined?(Turn)); SlugProbe.new.slug)"
CASES = [["d6_inflector control", nil, "'a'", "SlugProbe#squished"], ["d6_inflector slug", nil, "Object.new", "SlugProbe#slug"]].freeze
