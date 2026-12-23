# A configuration of I18n of the app's own, set in a method.
SHOP = { "write" => { "app/models/odd_config.rb" => "class OddConfig < I18n::Config\n  def backend = Odd.new\n  class Odd\n    def transliterate(*) = \"a\".mb_chars\n  end\nend\n",
  "app/models/cfg_probe.rb" => "class CfgProbe\n  def self.arm = I18n.config = OddConfig.new\n  def slug = \"Ü\".parameterize\n  def squished = \" a \".squish\nend\n" } }.freeze
CASES = [["control", nil, "'a'", "CfgProbe#squished"], ["parameterize, another I18n.config", nil, "CfgProbe.arm; CfgProbe.new.slug", "CfgProbe#slug"]].freeze
