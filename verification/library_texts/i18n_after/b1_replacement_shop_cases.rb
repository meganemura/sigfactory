SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug(l = nil) = \"Ü\".parameterize(separator: \"-\", locale: l)\n  def squished = \" a \".squish\nend\n"} }.freeze
RUN = "SlugProbe.new.slug"
CASES = [["b1_replacement control", nil, "'a'", "SlugProbe#squished"], ["b1_replacement slug", nil, "Object.new", "SlugProbe#slug"]].freeze
