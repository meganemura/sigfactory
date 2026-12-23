SHOP = { "write" => {"app/models/slug_probe.rb" => "class SlugProbe\n  def slug = \"Ü\".parameterize(locale: :zz)\n  def squished = \" a \".squish\nend\n", "app/models/turn.rb" => "class Turn\n  def self.go\n    I18n.enforce_available_locales = false\n    I18n.backend.store_translations(:zz, i18n: { transliterate: { rule: ->(s) { s.mb_chars } } })\n  end\nend\n"} }.freeze
RUN = "(Turn.go; SlugProbe.new.slug)"
CASES = [["a9_store control", nil, "'a'", "SlugProbe#squished"], ["a9_store slug", nil, "Object.new", "SlugProbe#slug"]].freeze
