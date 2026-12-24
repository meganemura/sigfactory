# frozen_string_literal: true

# What the block puts in front gets another module, or a name that no text
# gives, so any def may be behind it.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "vendor/tracking/tracking.rb" => File.read(File.expand_path("../../fixture/shop/vendor/tracking/tracking.rb", __dir__))
      .lines.grep_v(/on_load\(:action_mailer\)/).join,
    "app/models/wet_kept.rb" => "module WetKept\n  extend ActiveSupport::Concern\n  included { prepend Front }\n\n  module Front\n    define_method(ENV.fetch(\"WET\", \"tit\") + \"le\") { 1 }\n  end\nend\n",
    "app/models/wet_crate.rb" => "class WetCrate\n  include WetKept\n  def title = \"a\"\nend\n"
  }
}.freeze
CASES = [["a name that no text gives", nil, "1", "WetCrate#title"]].freeze
