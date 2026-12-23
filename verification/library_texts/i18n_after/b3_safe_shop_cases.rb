SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü x\".html_safe.truncate(2)\n  def squished = \" a \".squish\nend\n"} }.freeze
RUN = "SlugProbe.new.slug"
CASES = [["b3_safe control", nil, "'a'", "SlugProbe#squished"], ["b3_safe slug", nil, "Object.new", "SlugProbe#slug"]].freeze
