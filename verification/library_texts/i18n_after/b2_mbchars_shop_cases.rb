SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü x\".mb_chars.parameterize\n  def squished = \" a \".squish\nend\n"} }.freeze
RUN = "SlugProbe.new.slug"
CASES = [["b2_mbchars control", nil, "'a'", "SlugProbe#squished"], ["b2_mbchars slug", nil, "Object.new", "SlugProbe#slug"]].freeze
